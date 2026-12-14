# The demo deck

Eight slides for the demo of 18 December: the question, the network and its peerings, the three
scenarios of [`../demo-script.md`](../demo-script.md) (D2, D4, D7), what is real and what is
simulated, and the five criteria. It frames the live demo and is its fallback: nothing else needs
to run.

The D2 and D4 slides replay **run 2 of the run-through** (14 December 2026,
[`../evidence/s7-2-run-through.md`](../evidence/s7-2-run-through.md)): the phone video on the
left, and on the right the network view ([`../network-view/`](../network-view/)) replaying the same
run's log, driven by the video's clock. Packets cross the peerings as the phone shows the payment
arriving; the totals, quotes, payments, hub and ledger panels follow. The view says on screen that
it is a replay of a recorded run.

## Run

    node presentation/serve.ts          # from the repository root, Node 26; port 8765 by default

Open `http://localhost:8765/presentation/` in a desktop browser. The small server serves the
repository on loopback with HTTP Range support, which the browser needs to seek in the video
(Python's `http.server` does not support ranges).

| Key | Does |
|---|---|
| → / ← (or a clicker's Page Down / Page Up) | next / previous slide |
| Space | play or pause the scene's video and replay |
| R | restart the scene |
| N | show or hide the speaker notes (the script's lines) |
| F | full screen |

The 1× / 2× / 4× buttons change the video's speed; the view follows.

## How the replay follows the video

- *Design choice:* `deck.js` holds the wall-clock time of the video's first frame (`VIDEO_T0`),
  and on every frame applies each log event whose `rec` time is at or before
  `VIDEO_T0 + video.currentTime`. A jump back rebuilds the view.
- *Runtime observation:* `VIDEO_T0` = 07:05:10.0 UTC, from two events seen on the phone: f02 shown
  paid at 89 s (payment sent 07:06:38.6) and f03 shown paid at 201 s (sent 07:08:31.3); both give
  the same offset to within half a second. The Simulator writes frames only when the screen
  changes, so a third anchor (a banner) was about 2 s off; the view may lead or lag the phone by
  about a second.
- Each scene starts from what happened before it, without its packets (the D4 slide opens with
  D2's 25.00 USD already received).

To show another recorded run, change `LOG_URL`, `VIDEO_T0` and `SCENES` in `deck.js`.
