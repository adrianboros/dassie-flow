# S5.6 — the network view, recorded runs of D2 and D4

Date: 2026-12-14 (UTC) · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with
`../patches/demo-scenario.patch`, `periphery-main-name.patch` and `front-door-consent-csp.patch`
(`git am`, in that order, in a worktree of its own) · `kidgarten-demo` at port offset 38000, a new
state directory · the loopback forwarder 443 → front door (`../harness/dev-443-forwarder/`) · the
harness `harness/orchestrator` at `3b37bda` plus this session's uncommitted changes, `ORCH_PORT=4856` ·
Node 26, Elixir 1.20 · the feed [`../harness/network-view-feed/`](../harness/network-view-feed/).

Labels: *source*, *inference*, *runtime observation* (the two runs below; logs in
[`s5-6-logs/`](s5-6-logs/), times UTC). Everything is synthetic: dev nodes from Dassie's public
vanity table, test XRP and test DSUSD on the dev environment's fake XRP Ledger. The payments were made
by hand from the iOS Simulator (Safari, the family's pay page, then the parent's own wallet), as
the harness's screens describe.

## The two runs

| | D2 (group collection) | D4 (cross-asset, 25 USD) |
|---|---|---|
| Log | [`s5-6-logs/d2-run.jsonl`](s5-6-logs/d2-run.jsonl), 876 events | [`s5-6-logs/d4-run.jsonl`](s5-6-logs/d4-run.jsonl), 1426 events |
| Obligation | `o-trip-f02`, 25.00 USD, payer d9 (pays DSUSD) | `o-trip-f03`, 25.00 USD, payer d10 (pays XRP) |
| Quote (adapter event, `seq` 4) | d9 → d6: debit 25.252525253 USD for 25.00 USD | d10 → d6: debit 50.509192259 XRP for 25.00 USD |
| Outcome | payment `sent`, 25.00 USD; incoming `completed`, 25.00 USD of 25.00 USD; collection total `trip` 25.00 USD | payment `sent`, 50.124292205 XRP sent for 25.00 USD received; incoming `completed`; `trip` 25.00 USD |
| Hops reported | d9→d5: 406, d5→d6: 337 | d10→d5: 684, d5→d6: 525 |
| Hub operations kept | DSUSD hub: 81 `hold-fund`, 2 `withdraw` | XRP hub: 83 `hold-fund`, 4 `withdraw`; DSUSD hub: 39 `hold-fund`, 2 `withdraw` |
| XRP Ledger transactions | 2 (the school's two DSUSD withdrawals, 10.29967 and 12.39963) | 8 (see below) |
| Span of the run | 00:33:06 – 00:36:04 | 00:36:19 – 00:39:00 |
| Replay digest (Node, and the static page with the harness stopped) | `d8d86106` | `651a3833` |

*Runtime observation:* in D4 the converting node's two hubs both move. The payer's XRP deposit
(53.357692 XRP, from d10) reaches the XRP hub; d5 withdraws XRP four times (11.299440, 11.799350,
11.199330, 11.799190); d5 deposits 16.745057 DSUSD into the DSUSD hub; d6 withdraws DSUSD twice
(11.848079, 11.578282). All eight ledger transactions are `tesSUCCESS`. The view shows each as a line
in "Settlement and the XRP Ledger" as it arrives (the panel keeps the last 40 lines, so at the end of
D4 three of the eight are still in it; all eight stay in the event log) and lights the lines `d5`–hub and hub–ledger that exist.

## What the view showed (page text and element checks, the live D2 and D4 pages)

- *Runtime observation:* the live page held every event as it arrived and its operations digest
  at the moment D4's payment ended, `1a28f949` over 1425 events, equals the replay's digest for the
  first 1425 events of the recorded log. The log's 1426th event is `run.end`, written when the
  harness stopped.
- *Runtime observation:* the static replay page, with the harness, the feed and the dev network all
  stopped, ended on `d8d86106` for D2 and `651a3833` for D4, the same digests as
  [`../harness/network-view-feed/replay_check.mjs`](../harness/network-view-feed/replay_check.mjs) in Node.
- *Runtime observation:* every element the view marks `data-nv` carries the `seq` of the event it
  was drawn from (0 without one, in the live D4 page, 273 elements, and in both replays). Every
  event in both logs has `src`, `seq` and `rec`; only `topology` and `caption` lines, and the
  `xrpl` lines (the fake ledger reports no close time through this feed), carry no `t`.
- *Runtime observation:* the amounts the page showed came from the adapter's events and the harness's
  totals, never from a hop: "trip: 25.00 USD received", the quote, the incoming payment and the
  outgoing payment lines. The lines carry hop counts (D4: d10–d5 684, d5–d6 525) and no amount.

## Time ordering (kept as reported)

- *Runtime observation:* in both runs the quote (adapter, `seq` 4) arrived before the first hop
  (`seq` 5) in arrival order, yet the quote's own time (D4: 00:37:06.310) is after the hop's own time
  (00:37:06.286). *Inference:* those first hops are the wallet's own probe packets for the quote, stamped by the
  node's clock, and the quote is stamped when the harness got the result. The log keeps both times and the arrival
  order, and the view orders by `seq` only.
- *Runtime observation:* settlement lines are not time-ordered with the hops that caused them: the
  ledger's lines have no time, so the view shows `·` for them and places them by arrival.

## Hop naming

*Inference* (recorded in every hop line's `basis`): a hop's far node is named by joining the packet's
condition between the sender's and the receiver's packet streams, because the packet's destination is a
node's own peering number, not a node id (*source:* Dassie
`crates/dassie-connector/src/endpoint.rs`, `EndpointId::Peer`). *Runtime observation:* in the debug
run, the join named `d10:0` as d5 and `d5:1` as d7 for a test payment d10 → d7 and later every hop in
D2 and D4 named a node of the topology; no hop in either log was unplaced (`unplacedHops` 0).

## Shapes checked against the real nodes

- *Runtime observation:* `listLedgers` on d5–d10 returns entries whose `depositAddress` is the node's
  XRP Ledger account; the feed first read `account`/`address`, got nothing, and now reads
  `depositAddress` (accounts then resolved for d5–d10).
- *Runtime observation:* the DSUSD hub's amounts carry 6 decimals (a deposit of `100000000` was
  100 USD); the XRP hub's `xrpl.tx` amounts are in drops-scale 6 as logged (D4: 53357692 is 53.357692 XRP).

## Not observed

- A hop on a line the topology does not draw (none occurred).
- A packet's amount or asset (the hop stream carries neither; *source:* Dassie `control.proto`, `Hop`).
- A route longer than two hops: both payments are routed d(payer) → d5 → d6 on single peerings.
- Replay of a run recorded from a simulation seed (the component supports `run.start` with `replay`,
  and the synthetic test covers it; no seed was run here).

## Left in the runs

- *Runtime observation:* family f01's payer d8 failed a second 3 USD payment ("the funds do not …")
  after one earlier payment in a trial run; I did not investigate (*inference:* the payer's hub
  balance was spent). The D2 run was made with family f02 instead.
- The settlement panel prints an XRP Ledger transaction in a hub currency by its 40-character hex
  currency code, not by "DSUSD". The log keeps the code as the ledger reports it.
