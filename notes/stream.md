# STREAM: how a payment is carried

STREAM splits a payment into ILP packets, encrypts what they carry, and has the receiver report
what arrived. Dassie implements it itself (`dassie-stream`), compatible on the wire with
`ilp-protocol-stream`. This note says what Dassie chooses and how it bounds an incoming payment.

**Revision.** Every *source* tag is at Dassie commit `610efe75` (the pin in `README.md`); paths are
relative to the Dassie repository. Labels: **source**, **inference**, **untested**. Nothing was run
for this note.

Read with: [payments.md](payments.md), [connector.md](connector.md) (largest packet, money in
flight).

## Shape

- **RFC 29, sans-IO, deterministic, bounded;** amounts are `u64` and rates exact ratios, never
  floats. The same code runs in the node, simulations and the browser (WASM). *source:
  `spec/areas/stream.md#shape`, `#in-the-browser-and-in-scripts`*
- **No receipts (RFC 39):** decoded, never issued. *source: `spec/areas/stream.md#receipts`*
- **Pinned** by golden vectors from the original and interop tests against `ilp-protocol-stream` in
  both directions. *source: `spec/areas/stream.md#what-pins-compatibility`*

## Credentials

- **Derived from a server secret and a random token** carrying the connection tag (the incoming
  payment's ID); the server keeps no table, and credentials survive restarts. Each receiver's
  secret derives from the node key at a path naming its ledger. *source:
  `spec/areas/stream.md#credentials-and-tokens`*
- **Each read of an incoming payment hands out fresh credentials:** one connection per paying
  payment, so a sender never takes another's delivery as its own. *source:
  `spec/areas/payments.md#receiving`*
- **Credentials are paid once;** a second outgoing payment needs a new read. *source:
  `spec/areas/payments.md#outgoing-payments`*

## How a receiver bounds a payment

- **Money limit:** the application (the incoming payment) sets what the connection may still
  receive, what it already counts, and a tolerance; streams accept money from the first packet and
  the payment bounds the connection. *source: `spec/areas/stream.md#money-limit`*
- **What a stream is told never falls** (RFC 29 §4.4.4); a packet over what was told is refused F99
  with the room in the reply; a packet within what was told but over what is left closes the
  connection. *source: same*
- **Nothing left closes the connection:** `NoError` when the total was reached, `ApplicationError`
  when the receiver stopped short. *source: same, `spec/decisions/full-or-stopped-short.md`*

## How a sender sends

- **AIMD congestion control** on packets in flight (the original sends one at a time); the
  connector still caps money in flight with a peer at 2.5 largest packets. *source:
  `spec/areas/stream.md#congestion-control`*
- **Rates are measured only when asked** (quotes), by volleys of unfulfillable probes; packets must
  deliver at least the quoted rate. *source: `spec/areas/stream.md#exchange-rates`,
  `spec/areas/payments.md#outgoing-payments`*
- **Failures:** F99 or a node's final error re-sends the money on a later packet (maybe another
  path); after a run of failures without progress money stops until the application acts; F08
  shrinks the packet; T and R classes back off. *source: `spec/areas/stream.md#responses`*
- **The last packet rounds up within the tolerance,** so a payment lands on its total or just past.
  *source: `spec/areas/stream.md#sending`*

## Packets per payment

- **The largest packet is 0.1 XRP or $0.10;** *inference*: a $10 payment is at least 100 packets,
  a $100 one at least 1,000. With at most 2.5 largest packets in flight per peer each way, *untested*
  how long that takes on a local network ([questions-for-a-run.md](questions-for-a-run.md) R7).
- **Inference:** for collections in whole euros or dollars, STREAM is the transport underneath
  Open Payments, not something an application drives; streaming small amounts is possible but not
  needed.
