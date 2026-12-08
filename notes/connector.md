# Connector: routing draw, fees, spread, conversion, swaps, the largest packet

What a Dassie node does with an Interledger packet: which next hop it picks, what it charges, how
it converts between assets and what inventory that needs, how it swaps with peers, and what the
largest packet means for a payment.

**Revision.** Every *source* tag is at Dassie commit `610efe75` (the pin in `README.md`); paths are
relative to the Dassie repository. Labels: **source**, **inference**, **untested** (an inference a
run should check). Nothing was run for this note.

Read with: [network.md](network.md) (how routes and peers come about),
[peer-protocol.md](peer-protocol.md) (how packets travel between peers).

## Who does what in the connector

| Role | Forwards between peers | Converts | Charges fee or spread | Swaps with peers | Label |
|---|---|---|---|---|---|
| Core node | yes, by route | yes, peer-to-peer transit across ledgers | yes, owner-set, 0 by default | offers swaps (`offer_swaps`, on by default); swaps by itself toward its curve (`swapping`, on by default) | source: `spec/areas/connector.md#routing`, `#swaps`, `#fees-and-spread` |
| Periphery node | no: a Prepare not beneath its own addresses gets F02 | only its own payments, through its uplink, which converts | nothing to charge | never offers swaps; swaps only toward targets its owner sets (none by default) or when its owner asks | source: `spec/areas/connector.md#a-periphery-node`, `#the-swap-service` |
| The node's own endpoints (owner's wallet, STREAM receiver and payer) | — | a packet **from a peer into** the owner's endpoints converts at spot, uncharged; the owner's own packets **never** convert | never charged | — | source: `spec/areas/connector.md#amounts-and-conversion`, `#routing` |

## How a route and a next hop are chosen

1. **Under `peer.`** (`peer.config` is ILDCP, `peer.swap.<scheme>` a swap): never routed.
   **Below the node's own address:** only its children and downlinks. **Beyond it:** the longest
   whole-segment prefix in the route table, which routing fills with up to four first hops per
   node. *source: `spec/areas/connector.md#routing`, `spec/areas/ilp.md#addresses`*
2. **Usable options:** an endpoint, not the packet's source (no bouncing), not draining, with a
   settlement method available. A route that leads only back to the source answers T01. *source:
   `spec/areas/connector.md#routing`*
3. **The draw, per packet.** Nothing is sticky per destination or per payment.
   - If some option has a method on the packet's **incoming ledger**, the draw is among those,
     each weighted by the **fees earned** on fulfilled packets through it on that ledger; a share
     `explore_ppm` = 100,000 (10 %) of draws gives every option the same chance; while none has
     earned, every draw is even. The packet keeps its ledger. *source:
     `spec/areas/connector.md#routing`, `crates/dassie-connector/src/config.rs`*
   - Otherwise the draw is even among all usable options, and the packet converts on the drawn
     hop's method with the best rate (compared by value relative to spot). *source: same,
     `#comparing-outputs`*
4. **Weights:** per peer and ledger, in memory only (a restart starts from nothing); a fee counts
   at Fulfill and **halves every `earnings_half_life_ms` = 1 hour**; Rejects count nothing; room is
   never a weight. A converting packet's fee, a swap's included, counts toward no hop. *source:
   `spec/areas/connector.md#routing`, `#fees-and-spread`, `crates/dassie-connector/src/config.rs`*
5. **Method by structure, never by room.** A method short of room answers T04 (or T05 for money in
   flight); the packet is never moved to another method or hop for it. *source:
   `spec/areas/connector.md#routing`*
6. **The owner's own payments** pick their first hop once per quote or payment: the first usable
   option by node ID with a method on the ledger the owner pays from; each packet then draws among
   options on that ledger. *source: `spec/areas/connector.md#routing`*

*inference:* with all fees at 0 every same-ledger draw is even, so multi-hop traffic spreads across
the kept first hops at random. A hop that starts charging a fee attracts more draws (it earns),
and loses its pull about an hour after it stops earning. *untested:* how many payments it takes
for a non-zero-fee hop to dominate.

## Fees and spread: what is charged where

- **Only transit between two peers is charged:** the owner's **fee** (ppm of the amount) and, on a
  conversion, the owner's **spread** (ppm). Packets to or from the node's own endpoints are never
  charged. *source: `spec/areas/connector.md#fees-and-spread`*
- **Both default to 0** (`Charges::default`: `fee_ppm: 0`, `spread_ppm: 0`). *source:
  `crates/dassie-connector/src/charges.rs`, `spec/decisions/exchange-rates.md`*
- **The fee rounds down,** so a packet too small to carry one passes free. *source:
  `spec/areas/connector.md#fees-and-spread`*
- **Booking.** Same ledger: `Dr source / Cr destination` for `in − fee`, and `Dr source / Cr
  Ls:revenue/fees` for the fee. Across ledgers: `Dr source / Cr Ls:revenue/fx` and
  `Dr Ld:expenses/fx / Cr destination`. The spread and the curve are **not booked per packet**:
  their gain is the net of the FX accounts, and can be negative. *source:
  `spec/areas/connector.md#booking-a-packet`, `#fees-and-spread`*
- **But conversion is not at spot even with both at 0.** The inventory curve (below) moves the rate
  from spot by the owner's rebalancing factor `k`, which is **on by default at 5 %**
  (`DEFAULT_REBALANCE_PPM = 50_000`). *source: `spec/areas/connector.md#inventory-pricing`,
  `crates/dassie-connector/src/pricing.rs`*
- **Settlement costs** (hub operation fees, XRP Ledger fees) are outside the connector; the swap
  service counts them as its own costs (`swap_costs_ppm`). *source:
  `spec/areas/connector.md#the-swap-service`* What they are is a settlement question, not covered
  here.

*inference:* the cost of a cross-asset payment through one converting node is its fee, its spread,
and the curve's deviation from spot, which favours bringing in the asset the node is short of and
penalises taking it out (uncapped). A quote measures the sum; the node's books show the fee alone
on `revenue/fees` and the rest as the net of `revenue/fx` and `expenses/fx`.

## How two assets are converted, and what inventory that needs

- **Rates.** One rate per currency relative to the dollar: the median of the sources that cover it
  and answered this cycle, once more than half did. A new node's sources: XRP from mainnet's
  XRP/RLUSD pool (its only source), fiat from four central banks. Rates older than an hour are not
  used; a conversion without a fresh rate gets **T00**. The dev environment serves a single
  Coinbase-format source. *source: `spec/areas/connector.md#exchange-rates`, `#sources`,
  `#amounts-and-conversion`*
- **Dollar tokens convert at par.** A dollar token's book and its hub's ledger take the dollar's
  rate; a de-peg is not detected. *source: `spec/areas/connector.md#inventory-pricing`*
- **The curve.** Each asset's share of the owner's total value, against an equal target per asset,
  gives a weight `w = (1 − k) + k · target / share`. A pair converts at `spot · w_in / w_out`, less
  the spread; at target, spot less the spread. The bonus for bringing in what the node lacks is
  capped at `1 + k`; the penalty for taking out what it lacks is not. *source:
  `spec/areas/connector.md#inventory-pricing`*
- **An asset is counted whole:** a hub's ledger counts together with the owner book on the XRP
  Ledger that funds the hub, and a move between them in flight counts toward the asset. *source:
  same, `spec/decisions/passive-rebalancing.md`*
- **Inventory needed.** To convert *into* asset B the node must hold B on the outgoing ledger:
  out of a ledger the owner holds too little on (after packets in flight and the packet's own move),
  nothing converts and the packet gets **T04**, however much of B it holds on another ledger.
  *source: `spec/areas/connector.md#inventory-pricing`*
- **Each packet pays its own impact:** priced at the worst state packets in flight can leave, after
  its own move, so no round trip gains. Near target a packet's impact is about `4k` times its share
  of the node's value. *source: same*
- **Exact integers**, rounding down, never floating point. *source:
  `spec/areas/connector.md#amounts-and-conversion`*
- **The node does not trade by itself on an exchange.** Rebalancing is passive: what flows through
  is priced to bring holdings back toward target. *source: `spec/decisions/passive-rebalancing.md`*

*inference:* a converting node needs, on each outgoing ledger, at least the largest packet times
the packets in flight, plus margin, in its own funds; how far a sustained one-way flow can run
before the curve's penalty or T04 stops it depends on the node's holdings and `k`. *untested.*

## Swaps between peers

- A node swaps asset A for B with a peer over two settlement methods of their peering: a Prepare
  to `peer.swap.<scheme ID>`, which the peer converts as transit (fee, spread, curve) and sends back
  on the other method. Never routed. *source: `spec/areas/connector.md#swaps`,
  `spec/decisions/peer-swaps.md`*
- **Priced by the peer's snapshot:** signed quotes and ladders per method, pushed to subscribed
  peers over the peer protocol, and served to anyone once over UDP (port 7768 by default). Only a
  core node that offers swaps has one. *source: `spec/areas/rate-feed.md`,
  `spec/areas/network.md#snapshot-subscriptions`*
- **When:** a core node swaps by itself while a peer's snapshot, valued at its own curve, clears
  its own costs (hub operation fee, XRP Ledger deposit fee). At most two largest packets in flight
  per peer. *source: `spec/areas/connector.md#the-swap-service`*
- **Market maker:** `dassie market-maker` drives one **periphery** node pinned to one or more core
  nodes (its targets), trading through their snapshots against an XRP Ledger pool and order book;
  it holds no books itself. On the testnet the project runs it on a VM of its own. *source:
  `spec/areas/rate-feed.md#market-maker`, `spec/areas/market-maker-vm.md`*

## The largest packet and what it means for a payment

- **Value.** Fixed in the build per ledger, never converted: **0.1 XRP** on XRP ledgers and **$0.10**
  on every dollar ledger (test stub, DSUSD, RLUSD). *source:
  `crates/dassie-connector/src/config.rs` (`XRP_PACKET`, `USD_PACKET`),
  `spec/decisions/limits-per-ledger.md`*
- **Above it, F08** with the amounts; a conversion that would come out above the outgoing ledger's
  largest packet gets F08 too. STREAM scales its packets by F08's data. *source:
  `spec/areas/connector.md#the-largest-packet`, `spec/areas/ilp.md#f08-data`*
- **Every link threshold is counted in it:** the cap on money in flight, the settlement trigger,
  the least settlement and the least default credit. *source: same,
  `spec/decisions/thresholds-in-packets.md`*
- **Money in flight** per peer, per method, each way: at most **two and a half** largest packets
  (`IN_FLIGHT_PACKETS = 2`, plus half). Past it, T05. A packet passes alone. *source:
  `spec/areas/connector.md#money-in-flight-with-a-peer`, `crates/dassie-connector/src/config.rs`*
- **Packet expiry:** a hop holds a packet at most 30 s (`max_hold_ms`); a packet that leaves less
  than one message window (1.6 s) is refused (R02). *source:
  `spec/areas/connector.md#handling-a-prepare`, `crates/dassie-connector/src/config.rs`*

*inference:* a payment of $10 is at least 100 packets on a dollar ledger, and a payment of 50 XRP at
least 500; with two full packets in flight per link, a payment's duration grows with its size and
the round-trip time of its slowest hop. Large collections and fundraiser contributions are many
packets, not one transfer. *untested:* the time a $10 and a $100 payment take on a local network.

## Checked statements

| Statement | Verdict | Basis |
|---|---|---|
| Packets route by longest prefix over link-state routes, next hops weighted by fees earned | **Confirmed, refined:** shortest paths, up to 4 first hops per destination; the weighted draw applies only among options that keep the packet's ledger; converting packets draw evenly | source: `spec/areas/network.md#routing`, `spec/areas/connector.md#routing` |
| Fees earned weigh next hops and count half after an hour; new peers get an occasional chance | **Confirmed:** half-life 1 h; 10 % of draws are even among all options (every option, not only new peers); weights reset on restart | source: `spec/areas/connector.md#routing`, `crates/dassie-connector/src/config.rs` |
| Owner-set fee and spread in ppm, charged only between peers, default 0 | **Confirmed;** but conversion still deviates from spot by the inventory curve, `k` = 5 % by default | source: `spec/areas/connector.md#fees-and-spread`, `crates/dassie-connector/src/charges.rs`, `crates/dassie-connector/src/pricing.rs` |
| Routing fees are a business model for a node operator | **Not supported as stated:** fees default to 0, routing rewards earning hops, converting packets earn no routing weight, and the spread's gain is a net that can be negative; the amount is something to measure | source: as above; the business conclusion is an inference |
| A node holding two assets converts at an inventory-priced rate; peers swap assets | **Confirmed** | source: `spec/areas/connector.md#inventory-pricing`, `#swaps` |
| A market maker is operated by the project on the testnet | **Confirmed:** a periphery node pinned to its targets, run on the project's VM; dev scenarios `market-maker` and `market-maker-two-targets` run one locally | source: `spec/areas/rate-feed.md#market-maker`, `apps/dev/src/scenario/scenarios.ts` |
| A payment travels as many small packets bounded by the largest packet per link | **Confirmed:** 0.1 XRP or $0.10 per packet, 2.5 packets in flight per method each way | source: `spec/areas/connector.md#the-largest-packet`, `#money-in-flight-with-a-peer` |
