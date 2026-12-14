// Tests of the network model, which has no DOM: node --test network-view/test/
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { NetworkModel, parseLog, formatAmount, linkKey } from "../network-view.js";

const log = parseLog(readFileSync(new URL("./synthetic.jsonl", import.meta.url), "utf8"));
const run = (events) => { const m = new NetworkModel(); for (const e of events) m.apply(e); return m; };

test("a log applied twice gives the same operations and digest", () => {
  const a = run(log), b = run(log);
  assert.deepEqual(a.ops, b.ops);
  assert.equal(a.digest(), b.digest());
});

test("every operation names the event that caused it, and that event is in the log", () => {
  const seqs = new Set(log.map((e) => e.seq));
  for (const o of run(log).ops) assert.ok(seqs.has(o.seq), JSON.stringify(o));
});

test("order is the log's order: a later seq with an earlier source time is applied later", () => {
  const m = run(log);
  const hubOp = m.ops.findIndex((o) => o.what === "hub.op");
  const hop = m.ops.findIndex((o) => o.op === "hop");
  assert.ok(hop < hubOp, "hub.op (t 10:00:01.500) comes after the hop (t 10:00:01.000) by seq");
  // the incoming.observed (t …00.900) has a later seq than the hops at 01.000 and is applied there
  const rec = m.ops.findIndex((o) => o.op === "receipt");
  assert.ok(rec > hop);
});

test("a hop is drawn only on a line the topology has; others are listed, not drawn", () => {
  const m = run(log);
  const hops = m.ops.filter((o) => o.op === "hop");
  assert.deepEqual(hops.map((o) => [o.from, o.to]), [["d10", "d5"], ["d5", "d6"]]);
  assert.equal(m.unplaced.length, 1);
  assert.equal(m.unplaced[0].to, "d99");
});

test("hops carry no amount, and the model keeps none for them", () => {
  const m = run(log);
  for (const o of m.ops.filter((o) => o.op === "hop")) assert.deepEqual(Object.keys(o).sort(), ["count", "from", "key", "op", "seq", "src", "to"]);
  assert.equal(m.hopCounts.get(linkKey("d5", "d10")).count, 1);
});

test("a settlement fact lights only lines the topology draws", () => {
  const m = run(log);
  const s = m.ops.filter((o) => o.op === "settlement");
  assert.deepEqual(s[0].links, [linkKey("d5", "hubX")]);
  assert.deepEqual(s[1].links.sort(), [linkKey("d5", "hubX"), linkKey("hubX", "xrpl")].sort());
});

test("amounts are formatted from the events' own scale", () => {
  assert.equal(formatAmount({ value: "25000000000", assetCode: "USD", assetScale: 9 }), "25.00 USD");
  assert.equal(formatAmount({ value: "51275724647", assetCode: "XRP", assetScale: 9 }), "51.275724647 XRP");
  assert.equal(formatAmount({ value: "625000", assetCode: "XRP", assetScale: 6 }), "0.625 XRP");
});

test("a line of another version is refused", () => {
  assert.throws(() => parseLog('{"v":2,"seq":1}'), /version/);
});
