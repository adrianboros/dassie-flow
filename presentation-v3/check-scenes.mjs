// Prints, for every scene of the deck, the digest its network view must show once the scene has
// played to its end (the same digest NetworkModel gives for those events, in the order the log has
// them), and checks each log's `seq` has no gap. Compare with `deck.players()` in the browser
// console (README.md, "Checks"). Usage, from the repository root, Node 26:
//   node presentation/check-scenes.mjs
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { NetworkModel, parseLog } from "../network-view/network-view.js";
import { RUNS, SCENES, SCREENS, sceneEvents } from "./scenes.js";

const here = dirname(fileURLToPath(import.meta.url));
const logs = new Map();
let failed = false;
for (const [key, run] of Object.entries(RUNS)) {
  const events = parseLog(readFileSync(resolve(here, run.log), "utf8"));
  events.forEach((e, i) => {
    if (e.seq !== i + 1) { failed = true; console.error(`${key}: seq ${e.seq} at line ${i + 1}`); }
  });
  logs.set(key, events);
}
for (const [key, scene] of Object.entries(SCENES)) {
  const run = RUNS[scene.run];
  const m = new NetworkModel();
  const evs = sceneEvents(logs.get(scene.run), scene, run.t0);
  for (const e of evs) m.apply(e);
  const played = (scene.to - scene.from) - (scene.cuts ?? []).reduce((s, c) => s + (c.to - c.at), 0);
  const atRate = played / (scene.rate ?? 1) + (scene.cuts ?? []).reduce((s, c) => s + c.holdMs / 1000, 0);
  console.log(JSON.stringify({ scene: key, run: scene.run, events: evs.length, lastSeq: evs.at(-1)?.seq, ops: m.ops.length, digest: m.digest(), unplacedHops: m.unplaced.length, videoPlayedS: +played.toFixed(1), rate: scene.rate ?? 1, secondsAtRate: +atRate.toFixed(1) }));
}
// The phone-screen timelines: each scene's video range is covered without a gap or an overlap, and
// every named node is in the log's topology.
for (const [key, scene] of Object.entries(SCENES)) {
  const list = (SCREENS[scene.run] ?? []).filter(([a, b]) => b > scene.from && a < scene.to);
  const nodes = new Set(logs.get(scene.run).find((e) => e.nodes)?.nodes.map((n) => n.id));
  let at = Math.max(scene.from, list[0]?.[0] ?? scene.from);
  if (!list.length || list[0][0] > scene.from) { failed = true; console.error(`${key}: screens start after ${scene.from}`); }
  for (const [a, b, kind, node] of list) {
    if (a > at) { failed = true; console.error(`${key}: screens gap ${at}-${a}`); }
    if (a < at && a !== list[0][0]) { failed = true; console.error(`${key}: screens overlap at ${a}`); }
    if ((kind === "door" || kind === "wallet") && !nodes.has(node)) { failed = true; console.error(`${key}: ${kind} names ${node}, not in the topology`); }
    at = b;
  }
  if (at < scene.to) { failed = true; console.error(`${key}: screens end at ${at}, scene to ${scene.to}`); }
  console.log(JSON.stringify({ scene: key, screens: list.length }));
}
process.exit(failed ? 1 : 0);
