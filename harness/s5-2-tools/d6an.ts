// Reduces a hub event log (hubevents.ts output) to D6's tables: hold fundings (settlements),
// other hub operations, the nodes' own deposits and withdrawals, and hub account balances
// against floor and ceiling. XRP hub only; signer 5, 6, 7 are d5, d7, d10 on kidgarten-demo.
// Usage: node d6an.ts <hub-events.jsonl>
import { readFileSync } from "node:fs";

const SIGN: Record<string, string> = { 5: "d5", 6: "d7", 7: "d10" };
const sign = (s: unknown) => SIGN[String(s)] ?? String(s);
const hms = (ms: string | number) => new Date(Number(ms)).toISOString().slice(11, 23);
const xrp = (drops: string | number, places = 6) => (Number(drops) / 1e6).toFixed(places);
const pad = (v: unknown, n: number) => String(v).padStart(n);
const padR = (v: unknown, n: number) => String(v).padEnd(n);

type Op = Record<string, any>;
const ops = new Map<string, Op>();
const moves: [string, string, number, number, number, string, boolean][] = [];
const accts = new Map<string, number[][]>();
const times = new Map<number[], string>();

for (const line of readFileSync(process.argv[2], "utf8").split("\n")) {
  if (!line) continue;
  const r = JSON.parse(line);
  const ev = r.ev;
  if (!ev) continue;
  const { case: k, value: v } = ev.event;
  if (ev.scheme.replace("hub-xrpl-testnet-", "") !== "xrp") continue;
  if (k === "operation") {
    const key = [v.height, v.signer, v.sequence, v.kind].join("|");
    const had = ops.get(key);
    if (!had || (!had.purpose && v.purpose)) ops.set(key, v);
  } else if (k === "move") {
    moves.push([r.at.slice(11, 23), r.node, v.stage, v.direction, Number(v.amount), String(v.payment).slice(0, 10), v.byOwner]);
  } else if (k === "account") {
    const row = [Number(v.height), Number(v.balance), Number(v.reserve), Number(v.deposited), Number(v.withdrawn), Number(v.returned ?? 0)];
    times.set(row, r.at.slice(11, 23));
    accts.set(r.node, [...(accts.get(r.node) ?? []), row]);
  }
}

// By block height, then by sequence as written (a string), which only orders two signers'
// operations in the same block; it keeps the committed analysis reproducible byte for byte.
const sorted = [...ops.values()].sort((a, b) => Number(a.height) - Number(b.height) || (a.sequence < b.sequence ? -1 : a.sequence > b.sequence ? 1 : 0));
const out: string[] = [];
out.push("## hold-fund operations (a settlement is funding the payer's hold toward the payee), XRP hub, amounts in XRP");
out.push("time(UTC)      height signer  seq  hold  amount(XRP)  purpose(settle id) ");
for (const v of sorted.filter((v) => v.kind === "hold-fund")) {
  out.push(`${hms(v.timestampUnixMs)} ${pad(v.height, 6)} ${pad(sign(v.signer), 5)} ${pad(v.sequence, 4)} ${pad(v.hold, 4)}  ${pad(xrp(v.amount), 10)}  ${v.purpose || "-"}`);
}
out.push("");
out.push("## other operation kinds: count and total (XRP)");
const counts = new Map<string, [number, number]>();
for (const v of sorted) {
  const key = `${v.kind}\u0000${sign(v.signer)}`;
  const c = counts.get(key) ?? [0, 0];
  counts.set(key, [c[0] + 1, c[1] + Number(v.amount)]);
}
for (const [key, [n, a]] of [...counts].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))) {
  const [kind, signer] = key.split("\u0000");
  out.push(`${padR(kind, 10)} signer ${padR(signer, 4)} n=${padR(n, 4)} total=${xrp(a)}`);
}
out.push("");
out.push("## owner-book <-> hub moves (the node's own deposits and withdrawals), amounts in XRP");
const STG: Record<number, string> = { 1: "started", 2: "done", 3: "failed", 4: "late", 5: "given up" };
const DIR: Record<number, string> = { 1: "deposit", 2: "withdrawal" };
for (const m of moves) {
  out.push(`${m[0]} ${padR(m[1], 4)} stage=${STG[m[2]] ?? m[2]} ${DIR[m[3]] ?? m[3]} ${xrp(m[4])} payment=${m[5]}… byOwner=${m[6] ? "True" : "False"}`);
}
out.push("");
out.push("## hub account state events (balance, deposited, withdrawn; floor 90, ceiling 110, target 100 XRP)");
for (const n of ["d10", "d5", "d7"]) {
  let last = "";
  for (const a of accts.get(n) ?? []) {
    const state = a.slice(1).join(",");
    if (state === last) continue;
    last = state;
    const b = a[1] / 1e6;
    const flag = b < 90 ? "BELOW FLOOR" : b > 110 ? "ABOVE CEILING" : "";
    out.push(`${times.get(a)} ${padR(n, 4)} block ${pad(a[0], 3)} balance ${pad(b.toFixed(6), 10)} reserve ${(a[2] / 1e6).toFixed(2)} deposited ${xrp(a[3])} withdrawn ${xrp(a[4])} ${flag}`);
  }
}
console.log(out.join("\n"));
