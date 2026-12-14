// Replays a recorded run log in Node and prints the digest of the drawing operations, the number
// of events, the sources seen and any shown element that has no event. No browser, no harness.
// Usage: node replay_check.mjs <run.jsonl>
import { readFileSync } from "node:fs";
import { NetworkModel, parseLog } from "../../network-view/network-view.js";

const events = parseLog(readFileSync(process.argv[2], "utf8"));
const m = new NetworkModel();
const seqs = new Set();
let prev = 0;
for (const e of events) {
  if (e.seq !== prev + 1) throw new Error(`seq ${e.seq} follows ${prev}`);
  prev = e.seq;
  seqs.add(e.seq);
  m.apply(e);
}
const orphans = m.ops.filter((o) => !seqs.has(o.seq));
const by = {};
for (const e of events) by[e.src] = (by[e.src] ?? 0) + 1;
console.log(JSON.stringify({ events: events.length, ops: m.ops.length, digest: m.digest(), sources: by, opsWithoutEvent: orphans.length, unplacedHops: m.unplaced.length }));
