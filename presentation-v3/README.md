# The demo deck, V3

**V3 is a copy of [`../presentation/`](../presentation/) with one addition; the original stays as the
working backup.** V3 shows, on every scene, **which screen the phone shows now**: the phone's frame and
a caption change colour with the screen, and the view marks the owner. **Green:** a node's screen, with
a phone icon and a green ring on that node in the view (the paying parent's wallet, or the approval
page, which the front door serves). **Blue:** the harness app, which is not a node, so the view shows an
"App (harness)" chip instead. **Grey caption:** the browser's tab switcher between the two. Orange stays
the view's colour for packets. The timelines are `SCREENS` in `scenes.js`; how they were read from the
videos, and what is inference: [`../evidence/v3-phone-screens.md`](../evidence/v3-phone-screens.md). The
overlay is an explanation drawn over the replay, not logged events: the logs, the digests and
`check-scenes.mjs` results are the original's. Run it with `node presentation-v3/serve.ts` (or the
original's server: it serves the whole repository) and open
`http://localhost:8765/presentation-v3/`. V3 also ends differently: "what is real, and what is simulated" comes **before** the scenes (right after the network slide, so the screens are explained before they are seen), and the ending has a **Result** slide (success with limits, what went well, what went wrong, the issues found) and then the five criteria as the slide left up for questions: twelve slides, not eleven. The text below is the original's, with V3's paths and badge.

Eleven slides for the 8-minute demo of 18 December ([`../demo-script.md`](../demo-script.md)): the
question, the network and its peerings, the core scenarios D2, D4 and D7, then **three skippable
modules** (D10 the fundraiser, the chain, D9/F2 Kidgarten's node stopping), then the close: what is
real and what is simulated, and the five criteria. It frames the live demo and is its fallback:
nothing else needs to run.

Every scene slide replays a recorded run: the phone video on the left, and on the right the network
view ([`../network-view/`](../network-view/)) replaying the same run's log, driven by the video's
clock. The view's banner says "REPLAY OF A RECORDED RUN · not live".

| Scene | Recording | Shows | Default speed |
|---|---|---|---|
| D2, D4 | run 2 of the run-through, 14 Dec 2026 ([`../evidence/s7-2-run-through.md`](../evidence/s7-2-run-through.md)) | video 0–123 s and 123–211 s | 1× (press 2 for the 8-minute path) |
| D10 (module) | 15 Dec 2026 ([`../evidence/demo-v2-recordings.md`](../evidence/demo-v2-recordings.md)) | video 6–130 s: 62 s at 2× | 2× |
| Chain (module) | 15 Dec 2026, parts A and B of the chain | video 0–270 s: 67.5 s at 4× (V3; the original deck plays part B, 165–270 s, at 2×) | 4× |
| D9/F2 (module) | 15 Dec 2026 | video 9–402 s with two labelled cuts: 81 s at 2× | 2× |

Each module slide carries a yellow badge: "Module · 15 Dec 2026 · played at 2×". In V3 the view's
banner is the only "recording" notice on a scene; badges and footnotes carry only what is particular
to the slide, and the colour key is said once, on D2.

## Run

    node presentation-v3/serve.ts       # from the repository root, Node 26; port 8765 by default

Open `http://localhost:8765/presentation-v3/` in a desktop browser. The small server serves the
repository on loopback with HTTP Range support, which the browser needs to seek in the video
(Python's `http.server` does not support ranges).

| Key | Does |
|---|---|
| → / ← (or a clicker's Page Down / Page Up) | next / previous slide |
| Space | play or pause the scene; during a cut card, end the card at once |
| R | restart the scene |
| 1 / 2 / 4 | the scene's speed (the buttons do the same); the view follows |
| **S** | skip a module: on a module slide, go to the slide after it; on the slide just before a module, jump over it |
| **C** | jump to the *Result* slide (then the criteria) |
| N | show or hide the speaker notes (the script's lines) |
| F | full screen |

## How the replay follows the video

- *Design choice:* [`scenes.js`](scenes.js) holds, per run, the wall-clock time of the video's first
  frame (`t0`), and per scene the video range, the log range (by `seq`), the default speed and the
  cuts. On every frame the deck applies each log event whose `rec` time is at or before
  `t0 + video.currentTime`. A jump back rebuilds the view; a jump forward applies the skipped events
  in `seq` order. Each scene starts from what happened before it, without its packets (the D4 slide
  opens with D2's 25.00 USD already received; the chain opens with part A's 50.00 USD).
- *Design choice, cuts:* a cut pauses the video at `at`, shows a dashed card titled "Cut ·
  explanation, not an observation" (what is left out, with its wall-clock times) for `holdMs`, then
  jumps to `to`. The clock beside the video jumps too. The log is never edited or reordered.
- *Runtime observation, `t0`:* run 2 of the run-through: 07:05:10.0 UTC, from two events seen on the
  phone (f02 shown paid at 89 s, f03 at 201 s). The 15 Dec modules: from amounts on the payer's page
  in frames at known times against the log (D10 1.4 s, chain 3.5 s, F2 3.1 s after the recorder
  started; details in [`../evidence/demo-v2-recordings.md`](../evidence/demo-v2-recordings.md)). The
  Simulator writes frames only when the screen changes, so the view may lead or lag the phone by up
  to about a second.

To show another recorded run, add it to `RUNS` and a scene to `SCENES` in `scenes.js`, and a slide
with `data-scene` (and `data-module` for a skippable one) in `index.html`.

## Checks

    node presentation-v3/check-scenes.mjs   # from the repository root

prints, per scene, the digest its view must show once played to its end (the network view's
`NetworkModel.digest()` over the events the scene applies), the events, and the seconds at its
default speed; it fails if a log has a gap in `seq`. In the browser console, `deck.players()` gives
each scene's digest, ops and video time; play a scene to its end (or seek to it) and compare.
Checked on 15 Dec 2026 in the Claude app's built-in browser pane: every scene reached its digest by
seeking to the end, back and forward again, and by playing at 2×
([`../evidence/demo-v2-recordings.md`](../evidence/demo-v2-recordings.md), "Deck checks").
