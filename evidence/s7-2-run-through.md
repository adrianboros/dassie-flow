# S7.2 — The run-through of the demo script

The demo script ([`../demo-script.md`](../demo-script.md)) run end to end twice, each time from a
clean machine state, on 14 December 2026, on the iOS Simulator with Safari. Labels: *source*,
*inference*, *runtime observation* (logs: run logs and the capture in [`s7-2-capture/`](s7-2-capture/)).

**Result (runtime observation):** both runs finished every step of the script without help and
without a change to any code. Nothing was fixed, because nothing stopped the script. One run lost
about 1 min 50 s to a wallet login (below); the morning checklist now avoids it.

## What ran

| Part | What | From |
|---|---|---|
| Dassie | a new worktree at the pin `610efe75` with `demo-scenario.patch`, `periphery-main-name.patch`, `front-door-consent-csp.patch` applied by `git am` (all three applied cleanly), built as [`../notes/running-the-dev-network.md`](../notes/running-the-dev-network.md) says: `pnpm install --frozen-lockfile`, `build:wasm`, `cargo build --bin dassie`, the fake ledger example | committed patches |
| Network | `kidgarten-demo`, offset 24000, `--no-proxy --headless --no-watch`, a **new state directory per run** (A, then B) | the runbook |
| Port 443 | free on both runs (`lsof` printed nothing); the loopback forwarder `harness/dev-443-forwarder/forward-443.ts <dassie> 34300` | committed |
| Feed | `harness/network-view-feed/feed.ts` with `hop-naming.ts`, started after the network was ready, a new feed file per run | committed (`f9b4d14`, the CR1 hop naming) |
| Harness | `harness/orchestrator`, `ORCH_DEMO=1 ORCH_OFFSET=24000 ORCH_TODAY=2026-12-17`, `ORCH_NV_FEED`/`ORCH_NV_LOG`/`ORCH_NV_RUN`, a fresh `ORCH_STATE` (certificate from `mkcert localhost 127.0.0.1`, a new Ed25519 client key) | committed code, `main` at `f2d3311` |
| D7 | `harness/s5-3-front-door/`: `tamper-door.ts` in `body` mode on port 34399, `probe.ts` with `plan-tamper.json`, `resolve.exs` | committed |
| Phone | iPhone 17 Simulator (iOS 27.2), dev CA added with `xcrun simctl keychain … add-root-cert`, Safari | — |
| View | `https://localhost:4443/view`, opened after the harness was up, in the Claude desktop app's browser pane (a stand-in for the desktop browser window of the script; it only shows the view, no approval ran there) | — |

## Timings

Network start to ready (`kidgarten-demo is running`, then d5 `peers: 5` and two hubs "4 of 4
validators answering"; d9 and d10 relay connected): **run A 37 s, run B 32 s**. With the feed, the
harness and the door, the whole stack was up **about 45 s** after the start command (*runtime
observation*). The script's "about 3–4 minutes to ready" is generous; the Simulator setup (two
wallet logins, the app tab) took about 1 min 15 s more.

The script clock started with the app's home on the phone. Times are min:s on that clock. The runs
had no speaker, so each step ran as fast as the screens allowed; what matters is that every wait the
network imposes fits inside its slot.

| Script step (script time) | Run A | Run B | Expected (script) | Seen |
|---|---|---|---|---|
| Home, four collections (0:00) | 0:00 | 0:00 | four collections | same |
| Organiser, 600.00 owed, 0 of 20 (0:45) | 0:05 | 0:05 | as script | same |
| f02 quote (1:35) | 0:20 | 0:18 | 25.252525253 USD | **25.252525253 USD**, both runs |
| d9 approves in its wallet (1:55) | ≈0:44 | 1:05 | up to $ 27.77, they receive $ 25.00, one request at d6 | same |
| Packets d9 → d5 → d6 (2:30–3:00, "under 30 s") | 18 s | 17 s | under 30 s | first `sending` to `sent` |
| Waiting page moves on by itself (Safari, CSP patch) | yes | yes | yes, or use *Back to …* | yes |
| Organiser 25.00 / 575.00 / 1 of 20 (3:00) | 1:18 | 1:22 | as script | same |
| Reminders recorded for 19 families, not delivered (3:30) | ≈2:00 | 1:55 | as script | same |
| f03 quote (4:35) | 2:16 | 2:11 | ≈50.5 XRP | **50.509192259 XRP** (2.0204 XRP/USD), both runs |
| d10 approves (4:55) | 4:05 | 2:48 | up to XRP 55.56 | same |
| Packets d10 → d5 → d6, both hubs (5:20–6:00, "about 27 s") | 27 s | 27 s | about 27 s | same |
| Sent for 25.00 USD | 50.130316347 XRP (+0.26 %) | 50.117013864 XRP (+0.23 %) | +0.26 % over the test rate | close |
| Organiser 50.00 / 550.00 / 2 of 20 (6:00) | ≈4:45 | 3:24 | as script | same |
| D7 probes, real door (7:05) | 4:52 | 3:32 | verified | 3 of 3 verified, both runs |
| D7 probes, `body` door (7:35) | 4:52 | 3:33 | refused | 3 of 3 refused, "content-digest does not match the body", both runs |
| D7 `resolve.exs` through the `body` door (7:35) | 4:58 | 3:33 | `https://attacker.example/gnap` | same, both runs (0.5 s; the SDK was already cached) |

- *Runtime observation:* the two quotes were identical to the earlier runs' figures quoted in the
  script (`s5-6-runs.md`), on both runs. The conversion cost varied by a few hundredths of a percent
  between runs (+0.26 %, +0.23 %).
- *Runtime observation:* the network view showed hops d9 → d5 → d6 during D2 and d10 → d5 and
  d5 → d6 during D4, hub hold-funds and the XRP Ledger lines, as the script's "On the view" column
  says (captures 09, 17, 20). Run B's view log replays with **0 unplaced hops** of 1,953
  (`replay_check.mjs`: 2,298 events, digest `9c36116b`). This is the first run of the Open Payments
  flow, with a real approval in a wallet, together with the CR1 hop naming
  ([`s6-cr1-hop-naming.md`](s6-cr1-hop-naming.md)).
- *Runtime observation:* `d8 /pay/dsusd` answered 200 through the front door and verified as d8's,
  on both runs. [`../notes/demo-network.md`](../notes/demo-network.md) lists this as untested.
- *Inference:* with the script's spoken lines, the on-screen steps take about 3.5 min (run B), so
  the ten-minute script and the five-minute cut are paced by speech, not by the network.

## What broke

Nothing stopped the script. What went wrong, all on the phone, none in the network or the harness:

1. **The d10 wallet login lost its keystrokes (run A).** The phrase was typed about 2 s after the
   page was opened during step 2; the field kept only "adv", and two retypes went nowhere until the
   field was cleared with select-all and delete. It cost about **1 min 50 s** (approval at 4:05
   against 4:55 in the script, still in time). In run B both wallets were logged in before the
   clock started, each typed about 8 s after the page opened, first time right (*runtime
   observation*). *Inference:* the wallet page ignores typing while it is still loading (the nodes
   serve a development build of the wallet, as their log says).
2. **Safari held 53 tabs from earlier sessions.** Every approval page opens a new tab, so the tab
   switcher was crowded. Closed all tabs before run B; run B ended with 5.
3. **Taps lost to Safari.** A tap on *Open the approval page* right after *Review and pay* hit
   Safari's bottom toolbar, and a tap during a page change was dropped (twice in run B). Scrolling
   first, and waiting for the page to settle, fixed it each time.
4. **The Simulator's video recorder exited with code 1** when stopped with SIGINT; the file was
   complete (211 s, plays).

## What was fixed

Nothing in code, patches or the script: no change was needed for the script to run. The morning
checklist ([`../demo-checklist.md`](../demo-checklist.md)) takes up points 1–3.

## Not fixed: the list

| # | What | Why it waits | Who |
|---|---|---|---|
| 1 | The script's step 2 says to open d10's wallet and log in at 4:55; logging in then is what lost time in run A | the checklist logs both wallets in beforehand (tab 3); the script's line can say "tab 3, already logged in" | the owner, when next editing the script |
| 2 | The view ran in the desktop app's browser pane, not in a desktop Safari or Chrome window as the script asks | the pane showed it correctly; a desktop browser was not tried here | the owner, on the morning |
| 3 | `report.md` §14 still says the demo script has not been run end to end, and that the live view page was not checked in a browser | both are now runtime observations (this file); the report is the owner's to edit | the owner |
| 4 | `notes/demo-network.md` lists `/pay/dsusd` through the front door as untested | now observed for d8 (above) | a later edit |
| 5 | The conversion cost is said as "+0.26 %"; run B gave +0.23 % | say "about a quarter of a percent" | the owner, when speaking |
| 6 | The front door logs `WARN … no bootstrap nodes: no names are served` at start | its names were served on both runs; *inference:* logged before the nodes register | none for the demo |
| 7 | The capture is the phone only (video) and the view as still frames | a recording of both side by side needs the owner's own screen recording (below) | the owner, optional |

Done later on 14 December, at the owner's request: items 1, 3 (the run-through line; the view's
catch-up fixes stay listed as not checked), 4 and 5 were edited into `demo-script.md`, `report.md`
and `notes/demo-network.md`; item 2 is checked by the owner in a desktop browser.

## Three live payers (later on 14 December)

At the owner's request, D2 with the three live payers the scenario names: one more network from
clean (offset 24000), the same committed code, in the script's order with family f01 first
(*runtime observation*; log `s7-2-capture/three-payers-view.jsonl`, stills 21–22).

| Family | Payer | Asked | Quote | Packets (first `sending` to `sent`) | Sent |
|---|---|---|---|---|---|
| f01 (two children) | d8, Parent 1, DSUSD | 45.00 USD | 45.454545455 USD | 29 s, d8 → d5 → d6 | 45.00 USD |
| f02 | d9, Parent 2, DSUSD | 25.00 USD | 25.252525253 USD | 17 s, d9 → d5 → d6 | 25.00 USD |
| f03 | d10, Parent 3, XRP | 25.00 USD | 50.509192259 XRP | 27 s, d10 → d5 → d6 | 50.127354620 XRP (+0.25 %) |

- The organiser ended at **95.00 USD received, 3 of 20 families paid**; the view counted 697, 397 and
  688 packets on the three parents' peerings and 1,444 on d5 → d6, and its log replays with no
  unplaced hop (3,788 events, digest `d8df2664`).
- The XRP quote after two dollar payments was the same as on a fresh network (50.509192259 XRP), as
  the script says: a dollar payment forwarded by d5 does not move its conversion price.
- **Found:** a wallet's login belongs to its browser tab: opening d8's wallet in a new tab asked for
  the phrase again. And for f03 the approval page was not opened: the wallet approved, but no payment
  started until the wallet's *Back to localhost:4443* link was tapped, 2 min later; then it paid
  in 27 s. *Inference:* the app continues the grant when the approval comes back to it (the waiting
  page or the Back link), not by itself. Both points are now in the checklist.


In [`s7-2-capture/`](s7-2-capture/) (2.9 MB in all):

- `run2-phone.mp4`: run B on the phone, 3 min 31 s, recorded with
  `xcrun simctl io <device> recordVideo --codec=h264`, scaled to 360 px wide at 10 frames a second.
- `01-…` to `20-…`: ordered stills of run B (phone JPEGs, the view's frames 09, 17, 20, and
  `19-d7-terminal.txt`, the D7 terminal output).
- `run2-view.jsonl`: run B's network view log. It replays in the static view, with nothing running:
  `network-view/index.html?log=…` (see [`../network-view/README.md`](../network-view/README.md)).

A recording of the whole screen (phone and view side by side, with the presenter's voice) needs
macOS's own screen recording, which only the owner can start: press **Shift-Command-5**, choose
*Record Selected Portion* (or *Record Entire Screen*), under *Options* pick the microphone if a
voice track is wanted, click *Record*, run the script, then click the stop button in the menu bar.
The file lands on the Desktop.

## Logs kept outside the repository

The full run logs (network, harness, feed, recorder, probes, SDK output, the full-size video) of
both runs were kept in the run directory outside this repository; the two view logs and the probe
results are summarised above.
