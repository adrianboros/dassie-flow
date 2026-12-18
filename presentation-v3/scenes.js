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

// Which screen the phone shows, second by second of each video: [from, to, kind, node, detail] in
// video seconds, `to` exclusive. Kinds: "app" (the harness app: not a node, so it gets the App chip),
// "door" (the approval page the front door serves, node `fd`), "wallet" (the paying node's own
// wallet, node `node`), "tabs" (Safari's tab switcher, between screens: no owner). The kinds
// door/wallet/tabs were read from the video's header colours (white page, cream wallet, grey tab
// switcher; evidence/v3-phone-screens.md); the app's detail ("organiser's view", "payment page")
// from stills read by eye, good to about 2 s. An explanation drawn over the replay, not logged events.
export const SCREENS = {
  s72: [
    [0, 21, "app", null, "organiser's view"], [21, 42, "app", null, "parent's payment page"],
    [42, 48, "door", "fd"], [48, 54, "tabs"], [54, 72, "wallet", "d9"],
    [72, 95, "app", null, "parent's payment page"], [95, 123, "app", null, "organiser's view"],
    [123, 132, "app", null, "organiser's view"], [132, 151, "app", null, "parent's payment page"],
    [151, 153, "door", "fd"], [153, 158, "tabs"], [158, 174, "wallet", "d10"],
    [174, 206, "app", null, "parent's payment page"], [206, 212, "app", null, "organiser's view"],
  ],
  d10: [
    [0, 26, "app", null, "organiser's view"], [26, 46, "app", null, "parent's payment page"],
    [46, 52, "door", "fd"], [52, 57, "tabs"], [57, 78, "wallet", "d10"], [78, 83, "tabs"],
    [83, 102, "app", null, "parent's payment page"], [102, 135, "app", null, "organiser's view"],
  ],
  chain: [
    // Part A: Parent 1 (d8) and Parent 3 (d10) pay the teacher's node d9 (header colours to the
    // second; the app's detail from 1-second stills).
    [0, 5, "app", null, "organiser's view"], [5, 22, "app", null, "Parent 1's payment page"],
    [22, 25, "door", "fd"], [25, 30, "tabs"], [30, 46, "wallet", "d8"], [46, 51, "tabs"],
    [51, 75, "app", null, "Parent 1's payment page"], [75, 82, "app", null, "organiser's view"],
    [82, 100, "app", null, "Parent 3's payment page"], [100, 102, "door", "fd"], [102, 108, "tabs"],
    [108, 125, "wallet", "d10"], [125, 130, "tabs"], [130, 159, "app", null, "Parent 3's payment page"],
    // Part B: the teacher's node d9 pays the kindergarten d6.
    [159, 167, "app", null, "organiser's view"], [167, 187, "app", null, "teacher's payment page"],
    [187, 192, "door", "fd"], [192, 200, "tabs"], [200, 215, "wallet", "d9"],
    [215, 248, "app", null, "teacher's payment page"], [248, 275, "app", null, "organiser's view"],
  ],
  f2: [
    [0, 12, "app", null, "organiser's view"], [12, 28, "app", null, "parent's payment page"],
    [28, 30, "door", "fd"], [30, 35, "tabs"], [35, 54, "wallet", "d10"],
    [54, 392, "app", null, "parent's payment page"], [392, 414, "app", null, "organiser's view"],
  ],
};

// Each scene: its run, the part of the video it shows (`from`, `to`, seconds), the part of the log
// it plays (`seqFrom`, `seqTo`), its default speed, and its cuts. Before `seqFrom` only non-packet
// events are applied (the scene opens with what happened before it, without its packets).
// A cut pauses the video at `at`, shows its card for `holdMs` (wall time, whatever the speed), then
// jumps the video to `to`; the view then applies every event of the skipped part, in `seq` order.
// Core scenes keep their 1x default; module scenes default to 2x, the chain (parts A and B) to 4x.
export const SCENES = {
  d2: { run: "s72", from: 0, to: 123, seqFrom: 4, seqTo: 868, rate: 1 },
  d4: { run: "s72", from: 123, to: 211, seqFrom: 869, seqTo: Infinity, rate: 1 },
  d10: { run: "d10", from: 6, to: 130, seqFrom: 1, seqTo: Infinity, rate: 2, module: true },
  chain: { run: "chain", from: 0, to: 270, seqFrom: 1, seqTo: Infinity, rate: 4, module: true },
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
