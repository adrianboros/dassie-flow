# The network view's event format

The network view ([`../network-view/`](../network-view/)) draws a demo run from one input: a log of
events, one JSON object per line. It reads nothing else, so the same component runs live (the
harness feeds it the lines as they are written) and replays a recorded log from a static page with
no harness running. Every element it draws carries the `seq` of the event that caused it
(`data-seq`), so any shown element can be traced to a line of the log.

Labels as in `../CLAUDE.md`: *source*, *inference*, *runtime observation*; *decision* marks a choice
made in this format, open to challenge.

## Envelope (every line)

| Field | Meaning |
|---|---|
| `v` | `1` (*decision*: a change that invalidates a valid line is version 2) |
| `seq` | integer, 1, 2, 3…: the order in which the **recorder** wrote the line. The view and a replay follow it and never sort by anything else |
| `rec` | RFC 3339 UTC, milliseconds: when the recorder received the line. Pace of a replay only |
| `src` | where the fact came from (below) |
| `t` | RFC 3339 UTC, milliseconds, **the source's own time** for the fact, or `null` when the source gives none. Sources' clocks are not compared or merged |
| `kind` | what happened (below) |

## Sources

| `src` | What | Time `t` | Label |
|---|---|---|---|
| `recorder` | run start and end | the recorder's clock | |
| `topology` | which nodes and lines exist | none | *source:* `demo-network.md` (nodes, peerings, front door, hubs); lines are structure, not traffic |
| `hops` | a packet went from one node to another: the feed that follows each node's own `SubscribePackets` stream over its owner RPC, as the dev server does (*source:* Dassie `apps/dev/src/collect.ts`) | the sending node's `received_at_unix_ms`, its own clock | *runtime observation* when recorded |
| `adapter` | what the harness's Open Payments adapter reported (quote, incoming payment status, outgoing payment status, consent) | the adapter's event `occurredAt` (or the harness's clock for a quote) | *source:* `adapter-contract.md` §6, §8 |
| `harness` | what the harness holds after applying adapter events: collection totals | the harness's clock | |
| `hub` | hub operations and deposit/withdrawal moves of a node | the hub event's `timestampUnixMs` (operations) or the event's `observed_at_unix_ms`, when the node saw it by its own clock (moves) (*source:* Dassie `proto/dassie/owner/v1/hub_member.proto`, `HubEvent`) | *source:* `hubs.md`; S5.2 recorder |
| `xrpl` | a transaction of the dev XRP Ledger | the ledger's close time when the transaction carries one; `null` in every `xrpl` line recorded so far, since the fake ledger's stream gave none (*runtime observation*, `../evidence/s5-6-runs.md`) | *runtime observation* |
| `caption` | an explanation written by the demo's author | none | not an observation |

**Clocks.** The hop feed's times are node clocks; the adapter's and the harness's are the harness
machine's; the ledger's is the fake ledger's. On one Mac they agree to within the feed's delay, but
the log does not rely on that: the lag between the hop feed and the adapter's events is real and
shows as the order of `seq` (*runtime observation*, see the S5.6 as-built record). A late hop is
drawn late.

**How a hop's far node is named (*source*, since the fix of finding CR1; `../evidence/s6-cr1-hop-naming.md`).**
A packet's `destination` on a node's `SubscribePackets` stream is `peer:<n>`, that node's own number
for the peering (*source:* `crates/dassie-connector/src/endpoint.rs`, `EndpointId::Peer(u64)` at
revision `610efe75`), not a node id. The same record also carries `destination_node`, "the node ID of
the peer it came from, or went to; empty for an endpoint that is not a peer's, or a peering the node
no longer has" (*source:* `proto/dassie/owner/v1/debug.proto`, `Packet`; filled from the node's own
peering table in `crates/dassie-node/src/engine/core/mod.rs`, `traced`, and `rpc/ledger.rs`). The feed
(`../harness/network-view-feed/hop-naming.ts`) looks that ID up in the demo nodes' own IDs, read from
each node's `getBasicState`. Nothing is joined across nodes' streams, so the order they arrive in
cannot matter and a hop cannot be given a node two hops away. An earlier version joined the packet's
execution condition across the sender's and the receiver's streams (an *inference*); every hop of one
packet carries the same condition, so that join could name a payer's peering after the payee (CR1).
Per-hop fields do not rescue such a join: the stream reports amounts but no expiry (*source:*
`debug.proto`, `Packet`), and a hop that is not converted keeps its amount.

`basis` of a `hop` line is one of:

- `the node's own destination_node for the peering, looked up in the demo nodes' IDs` (`to` is a node id);
- `unplaced: the node reported no destination_node for this peering (one it no longer has)` (`to` is `null`);
- `unplaced: the reported destination_node is not one of the demo's nodes` (`to` is `null`).

A `hop` with `to: null` is never guessed; the view lists it as `hop.unplaced`. A first record of a
packet carries no destination yet, so a hop is written on the first record that has one, once per
packet and node.

**Hub operations.** The feed keeps `hub.op` lines of kind `hold-fund` and `withdraw` only (the
operations that move a node's money); a hub operation's `signer` is a hub account number, which the
feed maps to a node through `getHubStatus`. Both hubs' amounts carry 6 decimals, drops of XRP or millionths of a token (*source:* Dassie
`proto/dassie/owner/v1/hub_member.proto`, `SubscribeHubEventsRequest`; *runtime observation:* a
DSUSD deposit of `100000000` was 100 USD); the log keeps the hub's own number and scale.

**Reads.** The adapter returns read results (an incoming payment looked up, a list) rather than
emitting an observed event; the harness's recorder turns each one it applies into an
`incoming.observed` line, source `adapter`, the adapter's own time.

## Kinds

Amounts are `{value, assetCode, assetScale}` as in the adapter contract (a decimal-string integer).
A **hop carries no amount, asset or packet type** (*source:* Dassie `control.proto`, `Hop`); the feed
drops everything but `from` and `to`, and the view draws none on a packet.

| `kind` | `src` | Fields |
|---|---|---|
| `run.start` | recorder | `run` (a label), `scenario`, optional `replay: {seed, commit}` for a replayed simulation (the view then says so) |
| `run.end` | recorder | optional `reason` |
| `topology` | topology | `nodes: [{id, label, sub, role}]` with `role` one of `core`, `periphery`, `door`, `hub`, `ledger`; `links: [{a, b, kind}]` with `kind` one of `peer`, `relay`, `settles`, `ledger` |
| `hop` | hops | `from`, `to` (a node id, or `null` when the far node could not be named), `basis` (how `to` was named, see below). Drawn only if the topology has a line between them; otherwise it is listed in the log as `hop.unplaced` and not drawn |
| `quote` | adapter | `attempt`, `payer`, `receiver` (node ids), `debit`, `receive` (amounts) |
| `consent` | adapter | `attempt`, `payer` |
| `incoming.observed` | adapter | `node` (the receiver), `url`, `status`, `received`, `incoming` (amount or `null`), `adapterEvent` (the adapter's eventId) |
| `payment.status` | adapter | `attempt`, `payer`, `state`, `sent`, `receive`, `adapterEvent` |
| `totals` | harness | `collection`, `progress` (amount), `target` (amount or `null`) |
| `hub.op` | hub | `node`, `hub` (`xrp` or `dsusd`), `op` (the hub operation kind, e.g. `hold-fund`), `amount`, `purpose`, `touches: [[node, node]]` |
| `hub.move` | hub | `node`, `hub`, `direction` (`deposit`/`withdrawal`), `stage`, `amount`, `touches` |
| `xrpl.tx` | xrpl | `type`, `from`, `to` (a node id if the account is a demo node's, else the account), `amount`, `result`, `hub`, `touches` |
| `caption` | caption | `text`, `explains: true`. Drawn apart (dashed, italic) under the words "Explanation, not an observation" |

`touches` names the lines of the topology that a settlement fact concerns; the view lights a line
only if it is in the topology. The topology draws no line from a parent to a hub, so a parent's hub
operation is listed and its node pulses, but no line lights (*decision*).

## What the view must not do

- No amount on a packet; a route is never drawn, only the hops reported, each on its own line.
- No reordering and no merging of sources: `seq` is the order; two sources' times are displayed
  as given and never compared.
- No element without an event: nodes and lines come from the `topology` event, every number from an
  event with its `seq` beside it.

## Replay

`../network-view/index.html?log=<url>` (or a chosen file) applies the events in `seq` order; the
pace follows `rec` gaps (longer than 1.5 s are shortened, and the page says it is a replay). The
page prints a digest of the drawing operations; a live run and its replay show the same digest
(*runtime observation*, `../evidence/s5-6-runs.md`).
