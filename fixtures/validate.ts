// Validates the fixture set: every *.json here (except the schema) against fixtures.schema.json,
// then the checks a schema cannot make: unique ids and resolving references across the set,
// sums, schedules, the signup-payment setting, wallet addresses taken from the demo network notes,
// nothing real, coverage of the scenarios and failure cases, the totals each file expects, and a
// replay of every scripted failure case against a small reference model.
//
//   node fixtures/validate.ts <node_modules dir holding ajv and ajv-formats>
//
// Ajv 8 (JSON Schema draft 2020-12) with ajv-formats, strict except strictTypes (as the adapter
// contract's validator). Node 26 runs this file as is (type stripping); no build step.

import { createRequire } from "node:module";
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const modules = process.argv[2];
if (!modules) { console.error("usage: node fixtures/validate.ts <node_modules dir holding ajv and ajv-formats>"); process.exit(2); }
const require = createRequire(join(resolve(modules), "noop.js"));
const Ajv2020 = require("ajv/dist/2020").default;
const addFormats = require("ajv-formats").default;

const here = dirname(fileURLToPath(import.meta.url));
const ajv = new Ajv2020({ strict: true, strictTypes: false, strictRequired: false, allErrors: true });
addFormats(ajv);
const validate = ajv.compile(JSON.parse(readFileSync(join(here, "fixtures.schema.json"), "utf8")));
const demoNotes = readFileSync(join(here, "..", "notes", "demo-network.md"), "utf8");

let failures = 0;
const bad = (m: string) => { failures++; console.log(`FAIL ${m}`); };

const files = readdirSync(here).filter((f) => f.endsWith(".json") && f !== "fixtures.schema.json").sort();
const docs: Record<string, any> = {};
for (const f of files) {
  const d = JSON.parse(readFileSync(join(here, f), "utf8"));
  docs[f] = d;
  if (validate(d)) console.log(`ok   schema ${f}`);
  else { bad(`schema ${f}`); console.log(JSON.stringify(validate.errors?.slice(0, 6), null, 1)); }
}

// ---- merge the set ----
const kinds = ["wallets", "organisations", "members", "families", "collectors", "collections", "obligations"] as const;
const by: Record<string, Map<string, any>> = {};
for (const k of kinds) by[k] = new Map();
for (const [f, d] of Object.entries(docs)) for (const k of kinds) for (const e of d[k] ?? []) {
  if (by[k].has(e.id)) bad(`${f}: duplicate ${k} id ${e.id}`);
  by[k].set(e.id, e);
}
const has = (k: string, id: string, where: string) => { if (!by[k].has(id)) bad(`${where}: ${k} ${id} does not exist`); };
const big = (s: string) => BigInt(s);
const sum = (xs: string[]) => xs.reduce((a, b) => a + big(b), 0n);

// ---- nothing real ----
for (const w of by.wallets.values()) {
  const host = new URL(w.address).host;
  if (!(host.endsWith(".localhost") || host.endsWith(".localhost:" + host.split(":")[1]))) bad(`wallet ${w.id}: host ${host} is not a localhost name`);
  if (!demoNotes.includes(host)) bad(`wallet ${w.id}: host ${host} is not in notes/demo-network.md`);
  if (!/\/pay\/(xrp|dsusd)$/.test(w.address)) bad(`wallet ${w.id}: not an /pay/xrp or /pay/dsusd address`);
}
const raw = Object.values(docs).map((d) => JSON.stringify(d)).join("\n");
for (const [re, what] of [[/-----BEGIN/, "key material"], [/@[a-z0-9.-]+\.[a-z]{2,}/i, "an email address"], [/\+\d{6,}|\b\d{3}[ .]\d{3}[ .]\d{4}\b/, "a phone number"], [/https?:\/\/(?![a-z0-9.-]*localhost)/i, "a non-localhost URL"]] as const) {
  const m = raw.match(re as RegExp);
  if (m) bad(`file contents look like ${what}: ${m[0].slice(0, 40)}`);
}

// ---- references ----
for (const m of by.members.values()) { if (m.family) has("families", m.family, `member ${m.id}`); if (m.organisation) has("organisations", m.organisation, `member ${m.id}`); }
for (const f of by.families.values()) { f.guardians.forEach((g: string) => has("members", g, `family ${f.id}`)); (f.liveWallets ?? []).forEach((w: string) => has("wallets", w, `family ${f.id}`)); }
for (const c of by.collectors.values()) { has("wallets", c.wallet, `collector ${c.id}`); if (!by.organisations.has(c.owner) && !by.members.has(c.owner)) bad(`collector ${c.id}: owner ${c.owner} does not exist`); }
const collectorWallets = (col: any) => (col.legs ? col.legs.map((l: any) => l.collector) : [col.collector]).map((cid: string) => { has("collectors", cid, `collection ${col.id}`); return by.wallets.get(by.collectors.get(cid)?.wallet); }).filter(Boolean);
for (const col of by.collections.values()) {
  has("members", col.organiser, `collection ${col.id}`);
  for (const w of collectorWallets(col)) if (w.assetCode !== col.asset.assetCode || w.assetScale !== col.asset.assetScale) bad(`collection ${col.id}: wallet ${w.id} is ${w.assetCode}/${w.assetScale}, the collection ${col.asset.assetCode}/${col.asset.assetScale}`);
  const latest = col.scheduleOptions.flatMap((o: any) => o.parts.map((p: any) => p.due)).sort().pop();
  if (col.dueDate !== latest) bad(`collection ${col.id}: dueDate ${col.dueDate} is not the latest scheduled date ${latest}`);
}

// ---- obligations ----
const owedOf = (o: any) => sum(o.lines.map((l: any) => l.amount)) - sum((o.waivers ?? []).map((w: any) => w.amount));
const splitAmounts = (total: bigint, weights: number[]) => { const s = weights.reduce((a, b) => a + b, 0); const out = weights.map((w) => (total * BigInt(w)) / BigInt(s)); out[out.length - 1] += total - out.reduce((a, b) => a + b, 0n); return out; };
const perColl = new Map<string, any[]>();
for (const o of by.obligations.values()) {
  const w = `obligation ${o.id}`;
  has("collections", o.collection, w); has("families", o.family, w);
  const col = by.collections.get(o.collection), fam = by.families.get(o.family);
  if (!col || !fam) continue;
  (perColl.get(o.collection) ?? perColl.set(o.collection, []).get(o.collection)!).push(o);
  for (const l of o.lines) if (l.shares) {
    for (const s of l.shares) if (!(col.legs ?? []).some((g: any) => g.id === s.leg)) bad(`${w}: line ${l.id} names unknown leg ${s.leg}`);
    if (sum(l.shares.map((s: any) => s.amount)) !== big(l.amount)) bad(`${w}: shares of line ${l.id} do not sum to its amount (P11)`);
  } else if (col.legs) bad(`${w}: line ${l.id} has no shares in a split collection`);
  const owed = owedOf(o);
  if (sum(o.schedule.map((s: any) => s.amount)) !== owed) bad(`${w}: schedule sums to ${sum(o.schedule.map((s: any) => s.amount))}, owed is ${owed} (P10)`);
  const opt = col.scheduleOptions.find((x: any) => x.id === o.scheduleOption);
  if (!opt) { bad(`${w}: schedule option ${o.scheduleOption} is not in the collection`); continue; }
  if (opt.parts.length !== o.schedule.length) bad(`${w}: ${o.schedule.length} scheduled amounts, option has ${opt.parts.length} parts (P10)`);
  else {
    const amts = splitAmounts(owed, opt.parts.map((p: any) => p.weight));
    o.schedule.forEach((s: any, i: number) => {
      if (big(s.amount) !== amts[i]) bad(`${w}: scheduled amount ${i} is ${s.amount}, the option gives ${amts[i]}`);
      const expectDue = i === 0 && col.startsWithSignupPayment && opt.parts.length > 1 ? o.acceptedOn : opt.parts[i].due;
      if (s.due !== expectDue) bad(`${w}: due date ${i} is ${s.due}, expected ${expectDue} (P10)`);
    });
    if (opt.parts.length > 1 && col.startsWithSignupPayment && !o.acceptedOn) bad(`${w}: signup setting on but no acceptedOn`);
  }
  if (o.payer.mode === "live") {
    if (!(fam.liveWallets ?? []).includes(o.payer.wallet)) bad(`${w}: payer wallet ${o.payer.wallet} is not one of family ${fam.id}'s live wallets`);
    if (big(o.payer.expectedReceived) > owed) bad(`${w}: expectedReceived above owed`);
  }
  if (o.payer.mode === "simulated" && !o.simulation) bad(`${w}: simulated payer without a simulation`);
  (o.simulation?.reads ?? []).forEach((r: any) => { if (col.legs && !r.leg) bad(`${w}: read ${r.attempt} has no leg in a split`); });
}
for (const col of by.collections.values()) {
  const m = (perColl.get(col.id) ?? []);
  const ids = new Set(m.map((o) => o.family));
  if (ids.size !== m.length) bad(`collection ${col.id}: more than one obligation for a family`);
}

// ---- named shapes the scenarios need ----
const need = (c: boolean, m: string) => { if (!c) bad(m); };
{
  const trip = perColl.get("trip") ?? [];
  need(trip.length === 20, "D2: trip needs 20 obligations");
  need(trip.filter((o) => o.payer.mode === "live").length === 3, "D2: trip needs exactly 3 live payers");
  need(trip.filter((o) => o.payer.mode === "simulated").length === 17, "D2: trip needs 17 simulated payers");
  const kindsHeld = new Set([...by.collectors.values()].map((c) => c.kind));
  for (const k of ["school", "teacher", "parent"]) need(kindsHeld.has(k), `collector kind ${k} missing`);
  for (const k of ["school", "teacher", "parent"]) need([...by.collections.values()].some((c) => by.collectors.get(c.collector)?.kind === k), `no collection collected by a ${k}`);
  need([...by.collections.values()].some((c) => c.startsWithSignupPayment) && [...by.collections.values()].some((c) => c.kind === "camp" && !c.startsWithSignupPayment), "signup setting needs a collection with it on and one with it off");
  const split = by.collections.get("d3-split");
  need(split?.legs?.length === 2 && split.legs[0].collector !== split.legs[1].collector, "D3: two legs with different collectors");
  const fund = by.collections.get("d10-fundraiser");
  need(fund?.kind === "fundraiser" && fund.target === "1000000000000", "D10: a fundraiser with a target of 1,000 units");
  const withTwo = (perColl.get("trip") ?? []).find((o) => o.lines.length === 2 && by.families.get(o.family).guardians.length === 2);
  need(!!withTwo, "milestone: a family with two guardians and two seats");
}

// ---- expectations: recompute from the reads ----
type Calc = { owed: bigint; received: bigint; applied: bigint };
function calc(o: any, afterOrder: number): Calc {
  const owed = owedOf(o), last = new Map<string, bigint>();
  for (const r of o.simulation?.reads ?? []) if (r.order <= afterOrder) { const v = big(r.receivedAmount); if (v > (last.get(r.attempt) ?? 0n)) last.set(r.attempt, v); }
  let received = [...last.values()].reduce((a, b) => a + b, 0n);
  if (o.payer.mode === "live") received += big(o.payer.expectedReceived);
  return { owed, received, applied: received < owed ? received : owed };
}
for (const [f, d] of Object.entries(docs)) for (const e of d.expectations ?? []) {
  const colId = (d.collections ?? [])[0].id, col = by.collections.get(colId);
  const cs = (perColl.get(colId) ?? []).map((o) => ({ o, c: calc(o, e.afterOrder) }));
  const unmatched = sum((d.unmatchedReceipts ?? []).filter((u: any) => u.collection === colId && u.order <= e.afterOrder).map((u: any) => u.receivedAmount));
  const owed = cs.reduce((a, x) => a + x.c.owed, 0n), applied = cs.reduce((a, x) => a + x.c.applied, 0n);
  const received = cs.reduce((a, x) => a + x.c.received, 0n) + unmatched;
  const want: Record<string, string | boolean> = { received: String(received), owed: String(owed), outstanding: String(owed - applied), excess: String(received - unmatched - applied), progress: String(applied + unmatched), pledged: String(owed), target: String(col.target ?? ""), targetReached: col.target ? applied + unmatched >= big(col.target) : false, collectionState: col.state };
  for (const [k, v] of Object.entries(e.collection ?? {})) if (want[k] !== v) bad(`${f} expectation ${e.id}: ${k} is ${v}, recomputed ${want[k]}`);
  const states = e.obligationStates; if (states) {
    const paid = cs.filter((x) => x.c.owed > 0n && x.c.applied === x.c.owed).length;
    if (states.paid !== paid || states.paid + states.open !== cs.length) bad(`${f} expectation ${e.id}: states ${JSON.stringify(states)}, recomputed paid ${paid} of ${cs.length}`);
  }
  console.log(`ok   expectation ${f} ${e.id}`);
}

// ---- cases: replay against a reference model ----
for (const [f, d] of Object.entries(docs)) for (const c of d.cases ?? []) {
  const o = by.obligations.get(c.obligation); has("obligations", c.obligation, `case ${c.id}`); if (!o) continue;
  const col = by.collections.get(o.collection); const owed = owedOf(o);
  let closed = col.state === "closed"; const att = new Map<string, string>(), level = new Map<string, bigint>(), seen = new Set<string>();
  const totals = () => { const received = [...level.values()].reduce((a, b) => a + b, 0n), applied = received < owed ? received : owed; return { received, applied, outstanding: owed - applied, excess: received - applied }; };
  c.steps.forEach((s: any, i: number) => {
    const w = `case ${c.id} step ${i + 1}`; let refused: any = null;
    if (s.do === "closeCollection") closed = true;
    else if (s.do === "createAttempt") {
      const t = totals(), active = [...att].find(([, st]) => ["created", "open", "receiving"].includes(st));
      if (closed) refused = { reason: "collection closed" };
      else if (active) refused = { namesAttempt: active[0] };
      else { if (big(s.requested) !== t.outstanding) bad(`${w}: requested ${s.requested}, outstanding is ${t.outstanding} (P15)`); if (seen.has(s.attempt)) bad(`${w}: attempt id reused`); seen.add(s.attempt); att.set(s.attempt, "open"); }
    } else {
      if (!att.has(s.attempt)) { bad(`${w}: observation of unknown attempt ${s.attempt}`); return; }
      const v = big(s.receivedAmount); if (v > (level.get(s.attempt) ?? 0n)) level.set(s.attempt, v);   // P21: a lower read changes nothing
      const cur = att.get(s.attempt)!;
      if (["open", "receiving"].includes(cur)) att.set(s.attempt, s.status === "completed" ? "complete" : s.status === "expired" ? "expired" : s.status === "receiving" ? "receiving" : cur);
    }
    const e = s.expect; if (!e) return; const t = totals();
    if (e.refused) { if (!refused) bad(`${w}: expected a refusal`); else for (const [k, v] of Object.entries(e.refused)) if (refused[k] !== v) bad(`${w}: refusal ${k} is ${refused[k]}, expected ${v}`); }
    else if (refused) bad(`${w}: refused unexpectedly (${JSON.stringify(refused)})`);
    if (e.attempts) for (const [a, st] of Object.entries(e.attempts)) if (att.get(a) !== st) bad(`${w}: attempt ${a} is ${att.get(a)}, expected ${st}`);
    for (const k of ["received", "applied", "outstanding", "excess"] as const) if (e[k] !== undefined && e[k] !== String((t as any)[k])) bad(`${w}: ${k} is ${(t as any)[k]}, expected ${e[k]}`);
    if (e.obligation && e.obligation !== (owed > 0n && t.outstanding === 0n ? "paid" : "open")) bad(`${w}: obligation state differs from ${e.obligation}`);
  });
  console.log(`ok   case ${f} ${c.id}`);
}

// ---- coverage ----
const sc = new Set<string>(), fc = new Set<string>();
for (const d of Object.values(docs)) { d.serves.scenarios.forEach((x: string) => sc.add(x)); d.serves.failureCases.forEach((x: string) => fc.add(x)); }
for (let i = 1; i <= 10; i++) need(sc.has(`D${i}`), `no file serves D${i}`);
for (const x of ["F1", "F3", "F4"]) need(fc.has(x), `no file serves ${x}`);
const caseFc = new Set((docs["failure-cases.json"]?.cases ?? []).flatMap((c: any) => c.serves.failureCases));
for (const x of ["F1", "F3", "F4"]) need(caseFc.has(x), `no scripted case for ${x}`);

console.log(failures === 0 ? `all fixtures valid (${files.length} files, ${by.obligations.size} obligations, ${by.wallets.size} wallets)` : `${failures} failure(s)`);
process.exit(failures === 0 ? 0 : 1);
