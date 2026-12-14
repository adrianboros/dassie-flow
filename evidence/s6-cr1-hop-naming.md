# CR1 — naming a hop's far node in the network view's feed

Date: 2026-12-14 (UTC) · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with `../patches/demo-scenario.patch`,
`periphery-main-name.patch` and `front-door-consent-csp.patch` (`git am`, in a worktree of its own,
since removed) · `kidgarten-demo` at port offset 40000, a new state directory · the loopback forwarder
443 → front door · the feed and the harness recorder of this repository · Node 26, Elixir 1.20.

Labels: *source*, *inference*, *runtime observation* (log: [`s6-cr1-logs/`](s6-cr1-logs/), times UTC).
Test assets only: dev nodes, test XRP and test DSUSD on Dassie's fake XRP Ledger.

## The finding

*Inference* (code review, `s6-2b-check.md` row CR1): the feed joined a hop's far node by the packet's
execution condition across nodes' packet streams. Every hop of one packet carries the same
condition and the streams arrive in no fixed order, so a payer's peering could be named after the
payee and stay wrong for the run.

## 1. What a node's packet stream reports (*source*)

- `proto/dassie/owner/v1/debug.proto`, `Packet` (revision `610efe75`): `source`, `destination`
  (`peer:<n>`, the node's own number for a peering), `amount_in`, `amount_out`, `condition` ("the same
  on every hop"), `ledger_in`, `ledger_out`, **`source_node` and `destination_node`** ("the node ID
  of the peer it came from, or went to; empty for an endpoint that is not a peer's, or a peering the
  node no longer has"). There is **no expiry field**.
- `crates/dassie-node/src/engine/core/mod.rs` (`traced`) fills `destination_node` from the node's own
  peering table for a `peer:<id>` endpoint; `rpc/ledger.rs` writes it into the `Packet`. The repository's
  S3.2 and S5.1 scripts (`harness/s3-2-routes`, `harness/s5-1-books`) already read it.
- The earlier feed note said the far node could not be named without a join. That was wrong for this
  revision: it had looked at `EndpointId::Peer(u64)` and the dev collector (which looks up by node ID
  and so does not use the field) but not at the owner RPC's `Packet`.

**Decision (*inference* from the source above).** The rule the task proposed, matching the next hop by a
per-hop field, is not available: the expiry is not reported, and the amount changes only at a
conversion (d5 here; the hop payer → d5 keeps its amount into d5's incoming record, so amounts do not
separate hops in general). The reported `destination_node` makes any join unnecessary: a hop's far
node is a fact of the sender's own record, so it cannot be joined to a node two hops away.

## 2. The change

- `harness/network-view-feed/hop-naming.ts` (new): `HopNamer`. A packet whose `destination` is a peer is
  one hop, written once per node and packet on the first record that has a destination. Its far node is
  `destination_node` looked up in the demo nodes' own IDs, which `feed.ts` reads from each node's own
  `getBasicState` before it follows any stream. Where the node reports none, or an ID that is not a
  demo node's, the line is written with `to: null` and a `basis` that says why; the view lists it as
  `hop.unplaced` and draws nothing. Never a guess.
- `feed.ts` loses the condition join (`peerNode`, `pendingOut`, `pendingIn`, `waiting`).
- `notes/network-view-events.md`: the paragraph on hop naming and the `basis` values are rewritten
  (the far node is now *source*, not *inference*); `hop.to` may be `null`.
- Format of the log is unchanged otherwise; the view needed no change (a hop whose link is not in the
  topology was already `hop.unplaced`, and `null` has none).

## 3. The test (`harness/network-view-feed/hop-naming.test.ts`, `node --test harness/network-view-feed/`)

A three-node packet (payer d6, connector d5, payee d7), one condition on every hop, with each node's
stream events (the first record has no destination yet) delivered in all six orders. The file keeps the
former join as `legacyJoin`. *Runtime observation (the test run):* 13 tests pass with the view's
(5 new). Expected hops `d6>d5`, `d5>d7`:

| Order of the streams | Former join | New naming |
|---|---|---|
| d5, d6, d7 | d6>d5 d5>d7 | d6>d5 d5>d7 |
| d5, d7, d6 | d6>d5 d5>d7 | d6>d5 d5>d7 |
| d6, d5, d7 | d6>d5 d5>d7 | d6>d5 d5>d7 |
| d6, d7, d5 | **d6>d7** (payer joined to the payee; d5>d7 missing) | d6>d5 d5>d7 |
| d7, d5, d6 | d6>d5 (d5>d7 missing) | d6>d5 d5>d7 |
| d7, d6, d5 | **d6>d7** (as above) | d6>d5 d5>d7 |

So the former rule fails in three of six orders (the test asserts that it fails in at least one; the
new naming's test asserts every order). The test also covers: a hop written once however many records
the packet has; a missing or foreign `destination_node` written unplaced, `to: null`, with its basis;
a packet to a non-peer endpoint is no hop.

## 4. The network run

Start: the scenario of `notes/demo-network.md` at offset 40000; ready when d5 listed 5 peers and both
hubs "4 of 4 validators answering". The feed started after (it read each node's ID: d5–d10 matched
the IDs in `notes/demo-network.md`), then the harness recorder (`ORCH_NV_FEED`, `ORCH_NV_LOG`), then
two payments with `harness/s2-1-stream-pay` (STREAM, from the parent's BTP endpoint):

| | Payment 1 (D2-sized) | Payment 2 (cross-asset) |
|---|---|---|
| Route (*runtime observation*) | d9 → d5 → d6, `hub-xrpl-testnet-dsusd+usd` | d10 → d5 → d6, XRP hub to DSUSD hub |
| Sent | 25.252525253 USD (DSUSD) | 50.5 XRP |
| Received by d6 | 25.252525253 USD | 25.183941973 USD |
| Window (UTC) | 06:29:12 – 06:29:28 | 06:29:28 – 06:29:47 |

([`pay1-d9-d6.txt`](s6-cr1-logs/pay1-d9-d6.txt), [`pay2-d10-d6.txt`](s6-cr1-logs/pay2-d10-d6.txt)). *Not the
adapter path:* these are STREAM payments from the harness folder's script, not the orchestrator's Open
Payments adapter, which needs a person to give consent in a wallet; the recorder and the feed are the
real ones, so the log has no `quote`, `consent` or `payment.status` lines. The amounts are the
payer-side figures of the two earlier recorded runs (about 25 USD received), not their exact amounts.

Log [`s6-cr1-logs/cr1-run.jsonl`](s6-cr1-logs/cr1-run.jsonl) (*runtime observation*): 2515 events,
`replay_check.mjs` → `{"events":2515,"ops":2515,"digest":"ca063a01", "sources":{"recorder":2,"topology":1,"caption":1,"hops":2261,"hub":236,"xrpl":14},"opsWithoutEvent":0,"unplacedHops":0}`.

| Hops in the log | Count | By window (hop `t`, the sending node's clock) |
|---|---|---|
| d9 → d5 | 458 | 426 in payment 1's window, 32 in payment 2's |
| d5 → d6 | 1053 | 383 in payment 1's, 670 in payment 2's |
| d10 → d5 | 750 | 750 in payment 2's |

- Every one of the 2261 hops has a `to` that is a node of the topology and a line between its two
  nodes: **0 unplaced**. No hop names any other pair; in particular no payer → payee hop (d9 → d6, d10 → d6).
- Every hop's `basis` is `the node's own destination_node for the peering, looked up in the demo nodes' IDs`
  (2261 of 2261).
- The 32 d9 → d5 hops in payment 2's window are *inference*: late packets of d9's settlement with d5 after
  payment 1 (d9 made no payment in that window).

**What the run did not show.**
- It did not reproduce the old bug: the old code was not run on this network, and the two earlier logs
  (0 unplaced) were never affected. The unit test is what shows the former join failing.
- Every route here has two hops (payer → d5 → payee), so no packet crossed a longer path; the join the
  test exercises is the three-node case.
- No hop with a missing `destination_node` occurred (the unplaced paths are covered by the test only).
- The view page was not opened in a browser (the replay check is the model in Node).
- The feed's node-ID lookup assumes the nodes' own IDs are read from nodes that are up; a node that
  restarts with another identity would be unplaced until the feed restarts (*inference*).

## 5. Checks

`node --test harness/network-view-feed/ network-view/test/`: 13 passed. `mix test` in
`harness/orchestrator`: 159 passed. `make check`: clean. Everything started was stopped (the dev server,
fake ledger, forwarder, feed, harness: `pgrep` empty, port 443 free) and the worktree removed.
