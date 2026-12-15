// The deck's recorded runs and scenes, shared by deck.js (browser) and check-scenes.mjs (Node).
// No DOM, no dependencies.

// The recorded runs. `t0` is the wall-clock time of the phone video's first frame; `log` and
// `video` are relative to this folder. How each `t0` was calibrated: README.md, "How the replay
// follows the video".
export const RUNS = {
  // Run 2 of the run-through on 14 December 2026 (evidence/s7-2-run-through.md).
  s72: { log: "../evidence/s7-2-capture/run2-view.jsonl", video: "../evidence/s7-2-capture/run2-phone.mp4", t0: "2026-12-14T07:05:10.0Z" },
  // The three module recordings of 15 December 2026 (evidence/demo-v2-recordings.md).
  d10: { log: "../evidence/demo-v2/d10-view.jsonl", video: "../evidence/demo-v2/d10-phone.mp4", t0: "2026-12-15T11:24:26.2Z" },
  chain: { log: "../evidence/demo-v2/chain-view.jsonl", video: "../evidence/demo-v2/chain-phone.mp4", t0: "2026-12-15T11:31:21.2Z" },
  f2: { log: "../evidence/demo-v2/f2-view.jsonl", video: "../evidence/demo-v2/f2-phone.mp4", t0: "2026-12-15T11:38:06.5Z" },
};

// Each scene: its run, the part of the video it shows (`from`, `to`, seconds), the part of the log
// it plays (`seqFrom`, `seqTo`), its default speed, and its cuts. Before `seqFrom` only non-packet
// events are applied (the scene opens with what happened before it, without its packets).
// A cut pauses the video at `at`, shows its card for `holdMs` (wall time, whatever the speed), then
// jumps the video to `to`; the view then applies every event of the skipped part, in `seq` order.
// Core scenes keep their 1x default; module scenes default to 2x.
export const SCENES = {
  d2: { run: "s72", from: 0, to: 123, seqFrom: 4, seqTo: 868, rate: 1 },
  d4: { run: "s72", from: 123, to: 211, seqFrom: 869, seqTo: Infinity, rate: 1 },
  d10: { run: "d10", from: 6, to: 130, seqFrom: 1, seqTo: Infinity, rate: 2, module: true },
  chain: { run: "chain", from: 165, to: 270, seqFrom: 2191, seqTo: Infinity, rate: 2, module: true },
  f2: {
    run: "f2", from: 9, to: 402, seqFrom: 1, seqTo: Infinity, rate: 2, module: true,
    cuts: [
      {
        at: 106, to: 297, holdMs: 5000,
        text: "3 min 11 s of the recording left out (11:39:52 to 11:43:03 UTC). Kidgarten's node d5 has been down since 11:39:05: the payment stays at 7.89 of 25.00 USD, stuck, not failed, and the family is not counted as paid. At 11:43:06 d5 is started again, by hand, on its own data.",
      },
      {
        at: 303, to: 363, holdMs: 5000,
        text: "60 s of the recording left out (11:43:09 to 11:44:09 UTC). d5 is back and rejoins its peers; nobody touches the payment. It moves again at 11:44:12.",
      },
    ],
  },
};

// What a scene's view holds after it has played to its end: the events it applies, in order.
export function sceneEvents(events, scene, t0) {
  const end = Date.parse(t0) + scene.to * 1000;
  return events.filter((e) => (e.seq < scene.seqFrom ? e.kind !== "hop" : e.seq <= scene.seqTo && Date.parse(e.rec) <= end));
}
