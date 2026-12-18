# Network: membership, core and periphery, peering, routing

How Dassie nodes find each other, which of them forward for others, how many peers they keep, and
how a route is computed. Read from Dassie's spec and, where the spec defers to it, its code.

**Revision.** Every *source* tag below is at Dassie commit `610efe75` (the pin in `README.md`).
Paths are relative to the Dassie repository. Labels: **source** (spec or code, path given),
**inference** (reasoned from sources, not observed), **untested** (an inference a run should
check). No statement here is a runtime observation: nothing was run for this note.

Read with: [connector.md](connector.md) (what a node does with a packet: routing draw, fees,
conversion), [peer-protocol.md](peer-protocol.md) (the messages and transport),
[front-doors.md](front-doors.md) (reaching a node that has no public address).

## Roles at a glance

| Role | What it does | What it does not do | Label |
|---|---|---|---|
| **Core node** | Has a URL (public host, certificate from a public authority), is registered with a majority of bootstrap nodes and is in the core every node computes; forwards its peers' packets; takes downlinks; is paid at its own address `<scheme>.das.<node ID>`; publishes a rate snapshot and offers swaps if its owner allows | Does not become core by saying so: nothing in its link state says "core" | source: `spec/areas/network.md#the-core`, `spec/decisions/promotion-to-core.md` |
| **Periphery node** | Connects only to core nodes (its uplinks), always dialling out; is paid at child addresses `<uplink address>.<node ID>`; may be pinned to chosen uplinks; reaches core nodes over UDP or a WebSocket tunnel | Forwards nothing (a Prepare not beneath its own addresses gets F02); is in no node list and no other node's routes; takes no peering requests; offers no swaps and no snapshot | source: `spec/areas/network.md#periphery-nodes`, `spec/areas/connector.md#a-periphery-node`, `spec/decisions/core-and-periphery.md` |
| **Relay** | Any QUIC endpoint: copies bytes of a relayed stream to a node it already holds a connection to; every uplink is a relay for its downlinks; a node may also keep a "chosen relay" | Never dials the destination; never carries peer traffic (only Open Payments and owner-app streams); sees only ciphertext (TLS end to end inside the stream) | source: `spec/areas/peer-protocol.md#relayed-streams`, `spec/areas/node.md#a-chosen-relay` |
| **Front door** | A mode of the `dassie` binary (`dassie front-door`) that is a relay and an Open Payments client in one: serves `<node ID>.<domain>` and `<name>.<domain>` and passes Open Payments requests to the node | Is no node: no ledger, wallet or database; holds no node key; forwards no packets; serves no wallet | source: `spec/areas/http.md#front-doors`; details in [front-doors.md](front-doors.md) |
| **Bootstrap node** | Serves its node list, takes registrations, probes registrants' URLs; registrar for names; with the other bootstrap nodes forms the first core without promotion checks | Does not make a node core by listing it: core needs edges too | source: `spec/areas/network.md#bootstrap-nodes`, `#the-core` |

## How a node finds peers

1. **Bootstrap list.** A node is configured with bootstrap nodes (`DASSIE_BOOTSTRAP_NODES`), each
   named by ID, URL and both keys; the default is the public testnet's five. Tests and the dev
   environment set their own list. An empty list makes a node run alone (and core alone).
   *source: `spec/areas/network.md#bootstrap-nodes`, `spec/decisions/bootstrap-network.md`*
2. **Node lists and the majority.** The node polls each bootstrap node's list hash and downloads
   changed lists over a connection pinned to that bootstrap node's key. The network's *members* are
   nodes listed by strictly more than half of the **configured** bootstrap nodes; if more than half
   of the lists go stale, membership freezes rather than empties. *source:
   `spec/areas/network.md#node-lists-and-the-majority`*
3. **Registration.** Only a node with a URL registers. The bootstrap node probes the URL over QUIC
   (a `linkStateRequest` on a fresh connection pinned to the node's key) and checks it over HTTPS
   with a publicly issued certificate. Registration is free and throttled (global bucket, one per
   host and port, a cap per /24 or /48). A node without a URL registers nowhere. *source:
   `spec/areas/network.md#registration`*
4. **Link states.** Each node signs a self-description (URL, keys, advertised neighbors, settlement
   offers) that floods to peers; heartbeats, refreshes and an anti-entropy sweep repair loss. A link
   state of a node not in the table is dropped, so gossip alone cannot fill a table. *source:
   `spec/areas/network.md#link-states`*
5. **Auto-peering.** Candidates are table nodes with a fresh link state offering a settlement scheme
   both would settle on; nodes our routes do not reach come first, then majority nodes; one attempt
   at a time. A *bridge rule* adds one more outbound peering when a majority node stays unreachable,
   to join islands. *source: `spec/areas/network.md#looking-for-peers`*
6. **Only over a hub (or the test stub).** A scheme is a peering method only where both nodes name
   the same settlement hub (one of them at least with an account in it), or the scheme trusts
   without limit (only the test stub does). A scheme that would settle directly is never a method.
   A node also peers on a scheme only after it has synced with its ledger once. *source:
   `spec/areas/network.md#settlement-methods`, `#asking-and-answering`, `spec/decisions/hubs-only.md`*

### How many peers it keeps

| Bound | Value at the pin | Label |
|---|---|---|
| Target of **advertised** peers it looks for | 2 (`peer_target`) | source: `crates/dassie-peer/src/config.rs` (`Config::DEFAULT`) |
| Total core peerings | 8 (`max_peers`) | same |
| Outbound peerings it starts | target + 2 = 4 (`max_outbound`) | same |
| Inbound peerings it accepts | `max_peers` − target = 6 (`max_inbound`) | same |
| Downlinks (periphery nodes) per core node | 1,000 (`max_downlinks`), of which free receivers (never paid it a largest packet) at most half | same; `spec/areas/network.md#downlinks` |
| Uplinks a periphery node may be pinned to | up to 128 (`MAX_UPLINKS`) | source: `crates/dassie-peer/src/node/mod.rs` |
| First hops kept per destination | 4 (`MAX_FIRST_HOPS`) | source: `crates/dassie-peer/src/routing.rs` |

- Only *advertised* peers count toward the target, so a node whose peers go silent or stuck looks
  for others; downlinks never count. *source: `spec/areas/network.md#looking-for-peers`*
- **Slots by liquidity.** Over a hub, a node takes no more peers than its pool there covers at one
  largest packet each; when the pool stays short past a grace, it ends downlinks first (free
  receivers, newest first), then core peers, never the last. *source:
  `spec/areas/network.md#slots-by-liquidity`*
- *inference:* with the defaults, a small network settles at two or a few core peers per node; the
  demo topology's hub-and-spoke shape is the owner's pinning and scheme choice, not something
  auto-peering guarantees. *untested.*

## Core and periphery

**Every node starts in the periphery.** A node is core only when the signed data every node holds
says so. *source: `spec/decisions/promotion-to-core.md`*

- **The core**, computed by each node: of the majority nodes, the 2-core of edges that **both ends
  advertise** in fresh link states; of that, the component with the most bootstrap nodes; grown
  from its bootstrap nodes by every majority node with **two edges** into it (fewer with fewer than
  three bootstrap nodes). *source: `spec/areas/network.md#the-core`*
- **Becoming core** is a process the owner starts: a public host and a certificate from a public
  authority, funds in its own account in a hub it shares with its uplinks, two uplinks, registration,
  and then promotion by each uplink. *source: `spec/decisions/promotion-to-core.md#decision`*
- **Promotion checks** (an uplink advertises its downlink only while all hold): registered with the
  majority; good standing for `promotion_standing_ms` = 1 hour (5 minutes in dev timings) with more
  than 90 % of heartbeats answered; **funded** (its own hub account can fund one request to settle
  at the default credit per edge it needs, proved by the key's signature over its node ID in the
  link state); clock within bounds; answers at its URL over QUIC and over HTTPS; not banned; and the
  uplink has a free core relationship. *source: `spec/areas/network.md#promotion`,
  `crates/dassie-peer/src/config.rs`*
- **Own address after a wait.** A node uses `<scheme>.das.<node ID>` only after being core in its
  own view for `core_settle_ms` (2 minutes); until then it is paid beneath its core peers. Child
  addresses handed out earlier keep working while the peering lasts. *source:
  `spec/areas/network.md#the-core`, `crates/dassie-peer/src/config.rs`*
- **Forwarding follows routes, not the core label.** A node with a URL forwards its peers' packets
  while at least one peer it lists lists it back (`forwards`), even before it counts itself core;
  one with no such edge forwards nothing beyond its own address. *source:
  `spec/areas/network.md#the-core`*
- **Dev core.** In a debug build, nodes named in `DASSIE_DEV_CORE_NODES` are core outright, so dev
  and test networks have core nodes without the hour promotion takes. *source:
  `spec/areas/network.md#the-core`, `spec/decisions/promotion-to-core.md`*
- **Demotion.** A bootstrap node ends a registration whose URL fails its checks for longer than
  becoming core takes (`registration_failing_ms` = 2 hours); an uplink stops advertising a downlink
  that fails a check. *source: `spec/areas/network.md#registration`, `#promotion`*
- **A node without a hostname never leaves the periphery.** *source:
  `spec/areas/network.md#periphery-nodes`*

### Periphery nodes in practice

- Peers only with core nodes, up to the usual target, or exactly the nodes it is pinned to; a pin
  naming no reachable core node leaves it without an uplink rather than with one the owner did not
  choose. *source: `spec/areas/network.md#pinned-uplinks`*
- Its link state lists no neighbors and is seen only by its uplinks; no route leads to it; it is
  reached through its uplinks' child addresses. *source: `spec/areas/network.md#periphery-nodes`*
- Where UDP is blocked it carries QUIC over a WebSocket at `/quic` on the core node's HTTPS
  listener. *source: `spec/areas/peer-protocol.md#quic-over-websocket`*
- **Free receivers.** A periphery node receives without paying anything up front; it trusts its
  uplink with up to the credit it extends. *source: `spec/decisions/core-and-periphery.md`*
- **A periphery node is reachable only through others:** if its uplinks and relays are gone, nobody
  can pay it until it reconnects. *source: `spec/decisions/core-and-periphery.md#accepted`*

## Routing

- **Graph.** A breadth-first search from this node over edges that both ends advertise and whose
  link states are fresh. A one-sided claim of a link counts for nothing. *source:
  `spec/areas/network.md#routing`*
- **First hops.** Each reachable node's address gets up to four first hops on shortest paths; if
  more reach it, the node keeps those ranking lowest by an HMAC of their node IDs under a secret
  route key, so no node can grind its ID to be kept by everyone. *source:
  `spec/areas/network.md#routing`, `crates/dassie-peer/src/routing.rs`*
- **The packet-level choice** among those first hops (a weighted random draw by fees earned) is
  the connector's: see [connector.md, "How a route and a next hop are chosen"](connector.md#how-a-route-and-a-next-hop-are-chosen).
- A periphery node routes through its advertised uplinks, whatever they list. *source:
  `spec/areas/network.md#routing`*

### Advertising, withdrawal and why routes change

- A peer is advertised (and so routable) only while `peered`, confirmed recently, not banned, not
  held down, and not unavailable on every settlement method. *source:
  `spec/areas/network.md#advertised-peers`*
- **Hold-down** doubles with each flap (30 s to 1 h) and resets after a stable hour. *source:
  `spec/areas/network.md#advertised-peers`, `crates/dassie-peer/src/config.rs`*
- **A peer that does not settle loses its edge, not its weight.** A peer whose room in our books
  stays below one largest packet for the grace (`advertise_short_grace_ms` = 3 min: two unanswered
  requests to settle and a third's time), without settling, is *withdrawn*: no packet crosses the
  edge either way until room is back and the hold-down is over. If it stays short for as long as a
  silent peer is kept (`peer_dead_ms` = 24 h) while reachable, the peering is ended. A downlink
  owing nothing is never withdrawn for room. *source: `spec/areas/network.md#advertised-peers`,
  `#termination`, `crates/dassie-peer/src/config.rs`*
- *inference:* a route between two fixed nodes can change between payments for three independent
  reasons: the fee-weighted draw (per packet), withdrawal and hold-down of an edge, and link-state
  freshness. A demo should record the route each time rather than promise one.

## Peering lifecycle in one paragraph

A peering is `requesting`, `peered` or `terminating`. Withdrawing a peer from the link state is
prompt; ending a peering needs the owner's word, a peer silent or short of room for 24 h, a scheme
the node no longer runs, or a hub pool short past a grace. The node ending it collects first (waits
for its own settlements, asks the peer to settle once), then tells the peer. Accounts and the
settlement channel outlive the peering: what is owed stays owed for a later peering. Only the owner
bans. *source: `spec/areas/network.md#lifecycle`, `#termination`, `#bans`*

## What this means for an application provider running a node

- *inference:* to forward other participants' payments in a live-like network, a provider's node
  needs a public hostname and certificate, a funded hub account, two uplinks that promote it, and
  about an hour of good standing; in a dev network it can be named a dev core node instead.
- *inference:* parents' or members' nodes without a hostname are periphery nodes: they can pay and
  be paid through their uplinks, but carry nobody's traffic and are unreachable when all their
  uplinks and relays are down.
- *source:* a core node's exposure to each peer is bounded by its own limits: over a hub its
  credit is its own hold toward the peer, plus what is in flight (at most two and a half largest
  packets per method each way). `spec/engineering.md#each-node-keeps-its-own-books`,
  `spec/areas/settlement.md#credit`, `spec/areas/connector.md#money-in-flight-with-a-peer`.

## Checked statements

| Statement | Verdict | Basis |
|---|---|---|
| A provider's node can forward payments between other participants | **Confirmed, with conditions:** only while it has a URL and an edge both ends advertise; becoming core needs registration, a funded hub account, two promoting uplinks and an hour of standing; dev networks name core nodes outright; a periphery node forwards nothing | source: `spec/decisions/promotion-to-core.md`, `spec/areas/network.md#the-core`, `spec/areas/connector.md#a-periphery-node` |
| Nodes find each other through bootstrap nodes and peer on their own | **Confirmed;** default target 2 advertised peers, at most 8 core peerings | source: `spec/overview.md`, `spec/areas/network.md#peering`, `crates/dassie-peer/src/config.rs` |
| An honest node is "promoted" into the core | **Confirmed, with the process above;** nothing a node claims makes it core | source: `spec/decisions/promotion-to-core.md` |
| Peers that stop settling lose traffic | **Corrected in mechanism:** not through routing weights (room is never a weight) but by withdrawal of the edge after 3 minutes short of a largest packet, and ending the peering after 24 hours | source: `spec/areas/network.md#advertised-peers`, `spec/areas/connector.md#routing` |
| A hub validator role is open to participants | **Confirmed as a role, outside this note:** hub messages, founding by a sponsor and catch-up run on streams of their own; on the testnet four bootstrap nodes validate the default hubs (n = 3f + 1) | source: `spec/areas/peer-protocol.md#the-hubs-stream`, `spec/decisions/bootstrap-network.md` |
| A node outside the dev environment can join the test network | **Source says yes in principle:** the default bootstrap list is the public testnet's five nodes; a node with a hostname registers and may be promoted; one without stays periphery. Whether it works from a given host is *untested* | source: `spec/areas/network.md#bootstrap-nodes`, `spec/decisions/bootstrap-network.md` |
