# Peer protocol and ILP: how nodes talk to each other

The wire between Dassie nodes: transport, identity, link states, the messages that peer, carry
packets and settle, relayed streams, and what an outsider can and cannot see. Also the Interledger
packet formats Dassie carries.

**Revision.** Every *source* tag is at Dassie commit `610efe75` (the pin in `README.md`); paths are
relative to the Dassie repository. Labels: **source**, **inference**, **untested**. Nothing was run
for this note.

Read with: [network.md](network.md) (what the messages are used for),
[connector.md](connector.md) (what happens to a packet), [front-doors.md](front-doors.md).

## Transport and identity

- **QUIC only**, one UDP endpoint per node at its URL's host and port; the protocol version is the
  connection's ALPN (`dassie/2` at the pin, spoken alone). *source:
  `spec/areas/peer-protocol.md#versions`, `#quic`*
- **Keys, not certificates.** Each side presents a self-signed certificate for its Ed25519 node key,
  carrying its SLH-DSA key; the node ID is a hash of both. A dialler pins the ID it asked for; no
  certificate authority is involved, so QUIC needs no certificate for the hostname. TLS 1.3, hybrid
  X25519MLKEM768 key exchange. *source: `spec/areas/peer-protocol.md#quic`, `spec/overview.md`*
- **The sender is whoever the connection proved.** Nothing in a message names its sender; a copy
  of another node's request sent by someone else is that someone's request. *source:
  `spec/areas/peer-protocol.md#authentication`*
- **One connection per pair, used both ways.** A periphery node is reached only over connections it
  opened; it is never dialled. *source: `spec/areas/peer-protocol.md#quic`*
- **QUIC over WebSocket.** Where UDP is blocked, a periphery node tunnels the same QUIC packets over
  a WebSocket at `/quic` on a core node's (or a front door's relay host's) HTTPS listener, racing
  UDP; it can go through an HTTP proxy. A node with a URL dials over UDP only. *source:
  `spec/areas/peer-protocol.md#quic-over-websocket`*
- **Places by proved key.** Connections hold places in classes (core peers, downlinks, everyone
  else), so downlinks never take core peers' room. *source: `spec/areas/peer-protocol.md#quic`*

## Link states

- A signed self-description: URL, alias (unverified), both keys, settlement offers, advertised
  neighbors and extensions. Only a core node lists neighbors; a periphery node's link state has an
  empty URL with the periphery extension and floods nowhere. *source:
  `spec/areas/peer-protocol.md#link-states`*
- **Settlement offers** list the schemes a node takes peers on; over a hub, the hub's ID, its rules'
  hash and the node's account in it. Two nodes peer only on schemes both offer. *source:
  `spec/areas/peer-protocol.md#settlement-offers`*
- **Extensions:** type 2 periphery; 3 the snapshot UDP port (core nodes offering swaps); 4 how many
  more core peers a core node takes (so promotion seekers pick uplinks with room); 5 a hub account
  key's signature over the node ID (counts the account's funds for promotion). *source: same*
- **Verification** is ZIP-215 Ed25519 plus strict URL syntax, so all nodes agree on which states
  verify. *source: `spec/areas/peer-protocol.md#verification`*

## Messages, by purpose

| Purpose | Messages | Trust rule | Label |
|---|---|---|---|
| Membership | node-list hash and download, `registration` | lists only from a configured bootstrap node over a pinned connection; a periphery node's registration is refused | source: `spec/areas/peer-protocol.md#message-set` |
| Gossip | `linkStateUpdate`, `linkStateRequest` | trusted by signature, from anyone | same |
| Peering | `peeringInfoRequest`, `peeringRequest`, `methodOffer`, `peeringTermination` | the responder probes the requester's URL (none for a periphery node) and records the peering before answering | same, `spec/areas/network.md#asking-and-answering` |
| Packets | `methodPacket` (every Prepare, with the hub commitment on a hub method), `interledgerPacket` (Fulfill or Reject), `hubReject` | a Prepare needs an active peering and a method; Fulfills are resent until 200 | same |
| Settlement | `settlement`, `settlementRequest` | from any node with a settlement channel, peered or not; applied exactly once by sequence; a request leaves the amount to the debtor | same |
| Swaps | `subscription`, `snapshot` | snapshot verified under the peer's key, newer than the last | same, `spec/areas/rate-feed.md` |
| Names | `nameCommit`, `nameUnseal`, `nameRenew`, name-list reads | only registrars (bootstrap nodes) take them; others answer 409 | same, `#names` |

- **Nothing on the wire says credit.** A node knows only the credit it extends. *source:
  `spec/areas/peer-protocol.md#versions`*
- **Statuses with a meaning:** 400, 404, 408, 409, 413, 429 and 503 mean "not acted upon"; only then
  does the connector reject a Prepare at once (T05 on 429, T01 otherwise); everything else waits for
  expiry. A peering refusal is a 200 with `refused`. *source:
  `spec/areas/peer-protocol.md#statuses`*
- **Outbound guard:** only `https` URLs, no redirects, private and loopback addresses refused unless
  `DASSIE_PEER_ALLOW_PRIVATE` is set (dev and tests). *source:
  `spec/areas/peer-protocol.md#outbound-requests`*

## Relayed streams

- Any client asks a relay to join it to a destination by node ID and purpose; the relay copies
  bytes only to a node it **already holds a connection to**, and never dials. *source:
  `spec/areas/peer-protocol.md#relayed-streams`*
- **TLS end to end** inside the stream, pinned to the destination's key: the relay sees ciphertext
  and size only. *source: same*
- **Purposes:** `payments` (HTTP/1.1, Open Payments routes only, answered signed) and `owner` (a
  paired owner app's RPC). The wallet and the owner's HTTP endpoints are never served through a
  relay; **peer requests are never relayed**. *source: same, `spec/areas/http.md#relayed-streams`*
- **Every uplink relays for its downlinks**; a node may also keep a chosen relay. How a client
  learns which relays reach a node (records, home nodes) is not built. *source: same,
  `spec/roadmap.md#periphery`*

## Interledger formats

- ILPv4, ILP addresses, ILDCP and BTP 2.0 byte for byte as the RFCs define them, pinned by golden
  vectors; Dassie is stricter on address grammar and bounds lengths. Addresses compare by whole
  segments. F08 carries the amount data senders scale by. *source: `spec/areas/ilp.md`*
- A node's address is `<scheme>.das.<node ID>` (`test` in the test realm); a periphery node's lies
  beneath each uplink's. *source: `spec/overview.md`, `spec/areas/connector.md#a-periphery-node`*
- BTP clients connect at `btp+wss://:<token>@<host>/btp`, with per-token spending caps; money moves
  only in ILP packets. ILP-over-HTTP (RFC 35) is **not built**. *source:
  `spec/areas/connector.md#the-btp-server`, `#ilp-over-http`, `spec/roadmap.md#not-built-yet`*

## What an outsider sees

- *source:* anyone may read link states, node lists, name lists and peering info under a key of its
  own; link states are public and list every core node's advertised neighbors and settlement
  offers, so the core's graph and each core node's hubs are public. `spec/areas/peer-protocol.md#authentication`
- *source:* a core node's rate snapshot is public, signed and unencrypted.
  `spec/areas/rate-feed.md#signing`
- *inference:* a periphery node's existence is visible only to its uplinks, its relay and the
  registrars it registers names with; amounts and destinations of packets are visible to each hop
  they cross.

## Checked statements

| Statement | Verdict | Basis |
|---|---|---|
| No blockchain, no consensus between nodes; each keeps bilateral books | **Confirmed** | source: `spec/overview.md#what-dassie-is`, `spec/engineering.md#each-node-keeps-its-own-books` |
| A planned connector would let a regulated provider reach every Dassie node without bilateral agreements | **Not found in source:** the spec at the pin names Rafiki only as the reference for Open Payments' grant windows; the roadmap lists ILP-over-HTTP as not built and nothing about such a connector. No run can answer it | source: `spec/areas/payments.md`, `spec/roadmap.md` |
