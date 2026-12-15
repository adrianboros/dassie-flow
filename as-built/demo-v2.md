# Demo v2 — the 8-minute path, three recorded modules, the deck's scenes

Date: 2026-12-15 · Dassie revision: 610efe75 plus the three patches in `patches/`

## Built
- `demo-script.md`: a new top section, the 8-minute path (times per step with recorded scenes at
  2× and the narration counted at normal speed), what the audience sees live and recorded, the three
  modules with slot, length, story and lines, and the skip rule (D10 first, then the chain, D9/F2
  last; latest starts; keys). The ten-minute script is kept below as an appendix, headings one
  level down.
- Recordings, on three clean `kidgarten-demo` networks (offset 24000): D10, the chain (A and B) and
  D9/F2 with d5 killed and restarted; phone videos re-encoded small, view logs, stills, in
  `evidence/demo-v2/`; `evidence/demo-v2-recordings.md`.
- The deck: `presentation/scenes.js` (runs and scenes, shared), `deck.js` generalised (per-run log
  and clock, per-scene range, default speed, labelled cuts, keys S, C, 1/2/4), three module slides
  with a "recording of an earlier run" badge, `presentation/check-scenes.mjs`, README.
- `demo-checklist.md`: section 6, the deck; the chain and D9/F2 lines updated.

## Found
- All three modules ended in the expected totals (runtime observation): D10 20.00 of 1,000.00 XRP,
  2 %, 990 pledged; chain A 50.00 / B 50.00; D9/F2 down 4 min 1 s, finished at exactly 25.00 USD.
- Every scene reaches the digest the Node check computes, by seeking and by playing at 2× in the
  built-in browser pane.
- The Simulator recorder starts its first frame 1.4–3.5 s after the command, and after a long idle
  stamps frames oddly; clocks were calibrated from on-screen amounts against the log.
- With all three modules the path is 8:00 with no slack; the core alone is 4:30.

## Left
- Narration lengths are word-count estimates, not timed with the presenter.
- The deck was checked only in the Claude app's browser pane, not desktop Safari or Chrome.
- The payer's screen still does not say why a payment waits while d5 is down.

## AI use
- Model and task: Claude Opus 5.5 (the session began on Claude Sonnet 5.5), asked to plan the 8-minute demo with skippable modules, record D10, the chain and D9/F2 on the Simulator with their view logs, and generalise the deck's scenes with a labelled cut for the D9/F2 stall.
- Corrections: none by a person; it fixed its own errors (scene ends first trimmed before the final screens, a video clock first assumed equal across recordings, a badge saying one cut where there are two).
- Usage: the tool reports account-wide figures only: usage credits 27.32 USD of 100 spent and the 5-hour limit at 88 % at the end of this session; this session's context held about 473k tokens; per-session cost is not reported.
