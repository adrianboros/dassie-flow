# 15 Dec tests — D1 and D10 from clean, the view's catch-up, D9/F2 twice

Four tests run on 15 December 2026 on clean `kidgarten-demo` networks. Labels: *source*,
*inference*, *runtime observation* (run logs kept outside the repository; the in-page checker and
three phone captures are in [`s15dec-capture/`](s15dec-capture/)).

**Result (runtime observation):** all four tests have a result and none needed a code change.

| Test | Result | Fit for the live demo |
|---|---|---|
| 1. D1 and D10 from clean, phone | pass, both end in the totals `s4-3-d1.md` and `s4-3-d10.md` expect | yes |
| 2. View catch-up, three ways | pass: no gap in `seq`, no event drawn without a log line | yes |
| 3. D9/F2, run 1 and run 2 | pass twice: stuck while d5 is down, finishes at exactly 25.00 USD after d5 returns | **only as an optional, prepared segment** (see below) |

## What ran

| Part | What |
|---|---|
| Dassie | a new worktree at `e1e093a3` (the pin `610efe75` plus the three demo patches), built once; removed afterwards |
| Network | `kidgarten-demo`, offset 24000, a **new state directory per network** (A for tests 1 and 2, B for D9/F2 run 1, C for run 2); each log began "starting kidgarten-demo from scratch" |
| Port 443 | free (`lsof` printed nothing) |
| Harness | `harness/orchestrator` with `ORCH_DEMO=1`, a run label per network, `ORCH_NV_LOG` and `ORCH_RECORD` per network |
| Phone | iPhone 17 Simulator (iOS 27.2), dev CA in the Simulator keychain, Safari |
| Desktop browser | **the Claude desktop app's built-in browser pane**, not Claude in Chrome (a small viewport, not a full browser window) |
| Wallet | d10's, with its synthetic phrase from Dassie's public dev table |

## Test 1 — D1 and D10 from clean (network A)

| | D1 | D10 |
|---|---|---|
| Before | D1 0.00 of 10.00 XRP | 0.00 XRP of 1,000.00, 0 %, 0 contributions, 1,010.00 pledged |
| What ran | d10 paid the D1 payment, 10.00 XRP; quote debit 10.101010102 XRP; consent "up to XRP 11.11" | pledge o-d10-01, 20.00 XRP; quote debit 20.202020203 XRP; consent "up to XRP 22.22" |
| Packets | 07:49:12.9 → 07:49:19.0 (about 7 s) | first `sending` 07:51:25.96, `sent` 07:51:40.78 (about 15 s) |
| After | payer "paid"; harness total 10.00 XRP; `sent` 10.000000000 XRP; d10's wallet −10.00, balance 989.99 | 20.00 XRP, 2 %, 1 contribution, 990.00 pledged not paid, open |
| Matches | `s4-3-d1.md` | `s4-3-d10.md` |

- *Runtime observation:* "Check the collector's wallet now" on D10 left it at 0.00 right after D1: D1's 10 XRP
  sits in the same d7 wallet and was not counted towards the fundraiser.
- *Runtime observation:* only **o-d10-01** can be paid in the D10 fundraiser; the other pledges show
  "You pay from —" and have no pay button (they have no payer node).
- *Runtime observation:* the approval tab moved on to the Pay page by itself after approval.
- Total: about 3 minutes of tool time from D1's *Review and pay* to D10's progress page.

## Test 2 — the view's catch-up (network A, built-in browser pane)

The checker [`s15dec-capture/catchup-check.js`](s15dec-capture/catchup-check.js) is pasted into the
`/view` page console. It compares the page with `/view/log.jsonl`: a fresh `NetworkModel` applies
the whole log and its digest is compared with the page's; it counts holes in `seq`, drawing
operations without a log line, drawn elements with `data-seq` that name no log line, gaps in the
newest 200 rows, and whether the rows equal the log's tail.

| Variant | What was done | Page's digest = fresh digest | Ops (page = fresh = log) | `seq` holes | ops / elements without a log line | Rows contiguous and equal to the log tail |
|---|---|---|---|---|---|---|
| Cold load | baseline | `bc284d60` | 1061 | 0 | 0 / 0 | yes |
| A. socket dropped mid-payment | f03, 25 USD cross-asset (07:56:20 → 07:56:46.9); `liveSocket.disconnect()` at 07:56:24.6 (1291 ops), `connect()` at 07:56:36.6 (still 1291: about 800 events missed) | `dd2d144c` | 2475 | 0 | 0 / 0 | yes |
| B. reload mid-payment | D3 gift leg, 5 XRP (07:58:25.5 → 28.6); `location.reload()` at 07:58:27.0 (2568 ops) | `c40d9ccf` | 2661 | 0 | 0 / 0 | yes |
| C. tab closed, reopened mid-payment | D3 school leg, 25 XRP (07:59:49.2 → 08:00:04.3); a new tab opened on `/view` at about 07:59:54 | `ceb21aa7` | 3393 | 0 | 0 / 0 | yes |

- *Runtime observation:* in variant A the page stayed at 1291 ops for the whole drop, then showed
  2140 ops 20 s after reconnecting and 2475 at the end: it fetched the log again and applied the
  missed events in order.
- *Runtime observation, independent of the page:* `/view/log.jsonl` fetched with `curl` is
  byte-identical (`cmp`) to the harness's `ORCH_NV_LOG` file (3393 lines);
  `harness/network-view-feed/replay_check.mjs` on it printed 3393 events, 3393 ops, digest
  `ceb21aa7` (the page's), `opsWithoutEvent` 0, `unplacedHops` 0.
- *Runtime observation:* the totals on the view matched the harness: D1 10.00 XRP, trip 25.00 USD,
  D10 20.00 of 1,000.00 XRP, D3 30.00 XRP.
- *Not covered:* a drop by the network itself (Phoenix reconnecting on its own) was not made; the
  scripted `disconnect()`/`connect()` uses the same reconnect and gap-detect path (*inference*, from
  `lib/orchestrator_web/live/network_view_live.ex`). The pane's viewport is small; the page was not
  checked in a full browser window.

## Test 3 — D9/F2 as a test only (networks B and C, one run each)

d10 paid f03 (25 USD cross-asset, d10 XRP → school DSUSD through d5); d5 got `kill -KILL` 8 s after
the payment's first `sending`; it was started again by `harness/s6-1-recovery/respawn.ts` from d5's saved
`ps -E -ww` line after about 4 minutes. The quote was 50.509192259 XRP (2.0204 XRP per USD), approved up to 55.560111485 XRP.

| | Run 1 (B) | Run 2 (C) |
|---|---|---|
| d5 killed (UTC) | 08:03:35 | 08:13:09 |
| Payment stalled at | 15.9 XRP of about 50.1, `sending` | 15.3 XRP of about 50.1, `sending` |
| d5 started again | 08:07:40.65 (down 4 min 5 s) | 08:17:09.59 (down 4 min 0 s) |
| Payment moving again | 08:08:42.95 (62 s after the start) | 08:18:16.47 (67 s) |
| `sent` | 08:09:00.95, 50.130415999 XRP | 08:18:34.47, 50.130310590 XRP |
| Restart to finished | 80 s (18 s of packets) | 85 s (18 s of packets) |
| Kill to finished | 5 min 26 s | 5 min 25 s |
| Payer's phone while down | "Payment in progress", the quote text, "Approved and sent from your wallet. Waiting for the collector's wallet to confirm.", a *Check status* button; no error, no mention of a node being down | same (the phone was on the wallet's "Approved" page; the Pay tab showed the same text in run 1) |
| Payer's phone after | "Paid", "The collector's wallet confirmed 25.00 USD. Both guardians see the same." (page updated by itself) | same |
| Organiser while down | 7.942978011 USD received, 592.057021989 still due, **0 of 20 families paid** | 7.643473204 USD received, 592.356526796 due, 0 of 20 |
| Organiser after | 25.00 USD received, 575.00 due, **1 of 20 paid** | same |
| Result | **clean** | **clean** |

- *Runtime observation:* the payment was stuck, not failed, in both runs, and completed by itself at
  exactly 25.00 USD with no action on the harness; this matches `s6-1-d9-f2.md`. Nothing was
  paid twice and nothing was lost.
- *Runtime observation:* the organiser counts the part delivered so far as "received" while the
  family is not yet "paid"; the number moves while d5 is down (7.9 / 7.6 USD) and the organiser's
  reminder list leaves f03 out while its payment is in progress.
- *Source:* the dev server marks d5 failed ("exited with 137") and does not start it again
  (`apps/dev/src/environment.ts`, as `s6-1-d9-f2.md` recorded), so the restart is **a command run by hand** in a terminal with
  `DASSIE_CHECKOUT` set and d5's saved line. In the demo this means a prepared terminal tab.
- *Not repeated:* new payments while d5 is down (refused at the quote in `s6-1-d9-f2.md`); this test
  only watched the in-flight payment.
- *Runtime observation:* the saved line from `ps -E -ww` starts with `PID TTY TIME`; `respawn.ts`
  needs it removed (`sed -E 's/^ *[0-9]+ +[^ ]+ +[0-9:.]+ +//'`) or d5 does not start.

**Verdict.** It passed twice with the same shape, so the owner's rule (a clean double pass) is met.
It costs about 5 minutes of a stalled payment, a kill command and a restart command typed live,
and a payer screen that does not say why it waits. *Inference:* fit as an optional segment shown
from a prepared terminal, with the phone and the organiser on screen and a line saying the screen
is waiting, not failed; **not** fit for the main script's timing.

## Not fixed, for the list

1. The payer's screen during a d5 outage says "Waiting for the collector's wallet to confirm" and nothing else.
2. The dev server does not restart d5; the demo needs the by-hand `respawn.ts` command.
3. D10's other pledges cannot be paid in the demo (no payer node); only o-d10-01 can.
4. Wallet login in Safari: typed text is lost if the page is still loading, and once it was kept
   only as "advi" while the page processed the rest slowly (about 10 s). Select all, delete, retype
   fixed it; the field's "20 of 20 words" line is the check.
5. Safari collects dozens of tabs (28 at the end); the newest are last in the tab switcher, and a
   wallet tab from an earlier run (another node, or a stale network) refuses the phrase.
