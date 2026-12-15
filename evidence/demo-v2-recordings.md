# Demo v2 — the three module recordings and the 8-minute deck

Three skippable modules for the 8-minute demo ([`../demo-script.md`](../demo-script.md)), recorded
on 15 December 2026, each on its own clean `kidgarten-demo` network, and replayed in the deck
([`../presentation/`](../presentation/README.md)) beside the phone video of the same run. Labels:
*source*, *inference*, *runtime observation* (files in [`demo-v2/`](demo-v2/)).

**Result (runtime observation):** all three recordings ended in the totals the earlier runs expect;
each has a phone video, a network-view log that replays with no unplaced hop, and a deck scene that
played at 2× in a browser to the same digest as the log. No harness or Dassie code was changed.

## What ran

| Part | What |
|---|---|
| Dassie | a new worktree at the pin `610efe75` with `demo-scenario.patch`, `periphery-main-name.patch`, `front-door-consent-csp.patch` applied by `git am` (all clean), built as [`../notes/running-the-dev-network.md`](../notes/running-the-dev-network.md) says; removed afterwards |
| Network | `kidgarten-demo`, offset 24000, `--no-proxy --headless --no-watch`, a **new state directory per module**; each log began "starting kidgarten-demo from scratch"; ready (d5 `peers: 5`, two hubs 4 of 4) about 30 s after start |
| Port 443 | free; the loopback forwarder `harness/dev-443-forwarder/forward-443.ts <dassie> 34300` |
| Feed, harness | `harness/network-view-feed/feed.ts` and `harness/orchestrator` started as [`../demo-checklist.md`](../demo-checklist.md) says, `ORCH_DEMO=1 ORCH_TODAY=2026-12-17`, `ORCH_NV_FEED`, `ORCH_NV_LOG` (the view log kept here), `ORCH_NV_RUN="Demo v2 <module>"`; `ORCH_CHAIN=1` for the chain only |
| Phone | iPhone 17 Simulator (iOS 27.2), Safari, the dev CA trusted; Safari's tabs closed before each module; the payer wallets logged in first, in their own tabs, checked at "20 of 20 words" |
| Video | `xcrun simctl io <device> recordVideo --codec=h264`, stopped with SIGINT; re-encoded with `ffmpeg -vf "fps=10,scale=360:-2" -c:v libx264 -preset slow -crf 30 -movflags +faststart -an` |
| D9/F2 | d5 killed (`kill -KILL`) 8 s after the payment's first `sending` in the view log, by a watcher on that log; started again by [`../harness/s6-1-recovery/respawn.ts`](../harness/s6-1-recovery/README.md) from d5's saved `ps -E -ww` line (prefix `PID TTY TIME` removed) 4 min later |
| Deck check | the Claude desktop app's **built-in browser pane** (Chromium-based), `node presentation/serve.ts`; not checked in a desktop Safari or Chrome window |

Screen steps followed the checklist: the approval page was opened first (*Open the approval page*,
scrolled into view), then the logged-in wallet tab, *Review*, *Approve*; back to the app's tab.

## The recordings

| Module | Video (1×) | At 2× (deck scene) | Size | View log | Digest of the whole log | Unplaced hops |
|---|---|---|---|---|---|---|
| D10, the fundraiser | 134.8 s | scene 6–130 s: **62 s** | 1.08 MB | 701 events | `1b098e48` | 0 |
| Chain, A then B | 273.8 s | scene (part B) 165–270 s: **52.5 s** | 2.36 MB | 3,871 events | `a760817c` | 0 |
| D9/F2, d5 stopped | 413.5 s | scene 9–402 s with two cuts: **81 s** (71 s of video + 2 × 5 s cut cards) | 1.47 MB | 1,426 events | `731be10e` | 0 |

The full-size recordings (55, 179 and 44 MB) were kept outside the repository; the committed videos
are 4.9 MB in all. Each log's last line is the harness's `run.end`, written when it was stopped,
after the video ends; the scene digests below stop at the video's end.

### D10 (runtime observation)

d10 paid pledge o-d10-01: quote 20.202020203 XRP for 20.00 XRP, consent "up to XRP 22.22", one
payment request at d7. First `sending` 11:25:37.6 UTC, `sent` 11:25:50.7 (13 s of packets), d10 → d5 →
d7. The progress page before: 0.00 XRP of 1,000.00, 0 %, 0 contributions, 1,010.00 pledged; after:
**20.00 XRP, 2 %, 1 contribution, 990.00 XRP pledged, not paid, open** ([`demo-v2/d10-end.jpg`](demo-v2/d10-end.jpg)),
as `s15dec-tests.md` test 1 found.

### The chain (runtime observation)

| Leg | Payer → collector | First `sending` → `sent` (UTC) | Sent |
|---|---|---|---|
| A1 | d8 → the teacher's wallet (d9), 25 USD | 11:32:02.1 → 11:32:17.1 (15 s) | 25.00 USD |
| A2 | d10 (XRP) → d9, 25 USD | 11:33:21.7 → 11:33:48.8 (27 s) | 50.130430194 XRP, quote 50.509192259 |
| B | d9 → the school (d6), 50 USD, consent "up to $55.55" | 11:34:52.6 → 11:35:25.3 (33 s) | 50.00 USD |

Totals **A 50.00 / B 50.00** ([`demo-v2/chain-end.jpg`](demo-v2/chain-end.jpg)); the teacher's wallet
showed the two incoming 25.00 before paying B. First quote (11:31:32) to last credit (11:35:25) 3 min 53 s, with the
three logins done before. The deck plays part B only (52.5 s at 2×); part A is in the same video.

### D9/F2 (runtime observation)

d10 paid f03, 25.00 USD from XRP (quote 50.509192259 XRP). Watcher log [`demo-v2/f2-kill.log`](demo-v2/f2-kill.log),
restart line [`demo-v2/f2-respawn.txt`](demo-v2/f2-respawn.txt).

| Moment | UTC | Video (s) |
|---|---|---|
| first `sending` | 11:38:57.6 | 51 |
| d5 `kill -KILL` | 11:39:05.3 | 59 |
| stalled at | 7.893061826 USD received, 15.8 XRP sent; organiser **0 of 20 paid** ([`demo-v2/f2-02-organiser-d5-down.jpg`](demo-v2/f2-02-organiser-d5-down.jpg)); payer: "Waiting for the collector's wallet to confirm" ([`demo-v2/f2-01-payer-d5-down.jpg`](demo-v2/f2-01-payer-d5-down.jpg)) | 60–106 |
| d5 started again | 11:43:06.2 (down **4 min 1 s**) | 300 |
| payment moving again | 11:44:11.7 (65 s after the restart) | 365 |
| `sent` | 11:44:29.9, 50.130310396 XRP; **25.00 USD**, organiser **1 of 20** ([`demo-v2/f2-03-organiser-after.jpg`](demo-v2/f2-03-organiser-after.jpg)) | 383 |

Kill to finished 5 min 25 s; restart to finished 84 s with 18 s of packets: the same shape as both
runs of `s15dec-tests.md` test 3 (5:26 and 5:25). Nothing was paid twice.

- *Runtime observation:* while d5 was down the view log has three d10 → d5 hops (11:39:06, 11:39:34,
  11:40:03) and nothing else from the payment; no event says a node is down (the event format has no
  such kind, [`../notes/network-view-events.md`](../notes/network-view-events.md)). The deck's cut card
  says it instead, as an explanation.

## What was cut, and how

Only D9/F2 has cuts; the other scenes only start and end inside their video (D10 skips the first 6 s
of scrolling and the last 5 s on the final page; the chain starts at part B and ends on the totals).

| Cut | Video | Wall clock left out | Card says |
|---|---|---|---|
| 1 | 106 → 297 s | 11:39:52 – 11:43:03 (3 min 11 s) | d5 down since 11:39:05; stuck at 7.89 of 25.00 USD, not failed, family not counted as paid; d5 started again by hand at 11:43:06 |
| 2 | 303 → 363 s | 11:43:09 – 11:44:09 (60 s) | d5 rejoins its peers; nobody touches the payment; it moves again at 11:44:12 |

*Design choice:* a cut pauses the video, shows a dashed card titled "Cut · explanation, not an
observation" for 5 s (Space ends it), then jumps the video; the clock beside the video jumps with
it. The view log is never edited or reordered: after the jump the view applies every event of the
skipped part in `seq` order, so the view after a cut is the same as if it had played through. The
full video and the full log stay in [`demo-v2/`](demo-v2/).

## The video clocks (how each scene follows its video)

The Simulator writes a frame only when the screen changes, plus a repeat frame every 3 s, and every
60 s when the screen is idle for long. *Runtime observation:* the first frame came **1.4 s (D10),
3.5 s (chain) and 3.1 s (F2)** after the recorder was started, read from amounts on the payer's page
in frames at known times against the totals in the log (each frame gives an interval; the
intervals agree to within 0.1–0.5 s, and part B of the chain agrees with part A, so the clock does
not drift within a video). One exception: after the 4-minute idle in F2, the first frame (356.5 s)
already showed a value logged 12 s later, so frames stamped right after a long idle are not used.
`t0` per run is in [`../presentation/scenes.js`](../presentation/scenes.js). *Inference:* the view may
lead or lag the phone by up to about half a second.

## Deck checks (runtime observation)

`node presentation/check-scenes.mjs` gives the digest each scene must reach at its end: the events
before `seqFrom` without hops, then the scene's events up to the video's end.

| Scene | Events | Expected digest | Seek to end, back, forward (browser) | Played at 2× (browser), wall time |
|---|---|---|---|---|
| D2 (s7-2 run 2) | 868 | `3f5cfd3d` | same | 61.7 s (expected 61.5), same digest |
| D4 (s7-2 run 2) | 1,561 | `0545429b` | same | 43.9 s (44), same digest |
| D10 | 700 | `63239ac3` (= `replay_check.mjs` on the log before `run.end`) | same | 62.2 s (62), same digest |
| Chain (part B) | 2,006 | `6beabd6a` | same | 52.7 s (52.5), same digest |
| D9/F2 | 1,425 | `462dbf74` (= `replay_check.mjs` before `run.end`) | same | 81.2 s (81), same digest, cut cards at 106 s and 303 s (an earlier run on a range ending at 413.5 s: 87.8 s, same digest) |

Played in the Claude app's built-in browser pane (Chromium-based, about 800 × 600), the pane in
view; wall time from Play to the scene's own pause. The keys were checked the same way: S from D7
jumped over D10 to the chain, S on a module went to the next slide, C went to the close; 1/2/4 set
the speed.

## What broke

1. **The first character of a typed wallet phrase was lost once** (d10, first module: "dvice"); the
   field said "20 of 20 words, 1 not on the list". Select all, delete, retype fixed it, as the
   checklist says.
2. **Two taps were dropped** (the Back button right after a page change; the first long-press on the
   tabs button after a network switch). A tap during a page change is lost, as S7.2 found.
3. **A misplaced tap** opened the D3 organiser page once while closing tabs (no money moved).
4. **A wallet tab in the background shows stale amounts** until it is opened; frames from a tab
   switch were not used to calibrate the clocks.
5. **The recorder's timestamps after a long idle** (above): the F2 cut points avoid that stretch.

Nothing in the network or the harness failed.

## Not fixed, for the list

1. The payer's screen during a d5 outage says only "Waiting for the collector's wallet to confirm"
   (as `s15dec-tests.md` found).
2. The dev server does not restart d5; the recording used the by-hand `respawn.ts` command.
3. The deck was checked in the Claude app's built-in browser pane only, not in desktop Safari or
   Chrome, and at the pane's small size.
4. The narration lengths in the script are estimates (words at about 150 a minute), not timed with
   the presenter.
