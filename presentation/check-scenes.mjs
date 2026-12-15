// Prints, for every scene of the deck, the digest its network view must show once the scene has
// played to its end (the same digest NetworkModel gives for those events, in the order the log has
// them), and checks each log's `seq` has no gap. Compare with `deck.players()` in the browser
// console (README.md, "Checks"). Usage, from the repository root, Node 26:
//   node presentation/check-scenes.mjs
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { NetworkModel, parseLog } from "../network-view/network-view.js";
import { RUNS, SCENES, sceneEvents } from "./scenes.js";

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
process.exit(failed ? 1 : 0);
