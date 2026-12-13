# Node economics, as measured: fees, spread, liquidity and exposure

What it cost to pay through the demo's Kidgarten node (d5), what the node earned and booked, and
what liquidity and capital it needed, measured on two local `kidgarten-demo` runs with test assets (the second with d5's inventory
balanced).
**Test money only:** nothing here is a price, an income or a cost in real money, and nothing here
says that running a node pays.

**Revision.** Dassie `610efe75` (the pin in `../README.md`) with the three patches in
`../patches/`. Labels: **source** (Dassie spec or code, paths relative to its repository),
**inference**, **runtime observation** (the run in
[`../evidence/s5-1-d4.md`](../evidence/s5-1-d4.md), [`s5-1-d5.md`](../evidence/s5-1-d5.md),
[`s5-1-f5.md`](../evidence/s5-1-f5.md), [`s5-1-d4-balanced.md`](../evidence/s5-1-d4-balanced.md),
logs in `../evidence/s5-1-logs/`). Amounts: 1 largest
packet `P` = 0.1 XRP on an XRP ledger, $0.10 on a dollar ledger (*source:*
`crates/dassie-connector/src/config.rs`). Dev spot rate: 1 USD = 2 XRP (*source:*
`apps/dev/src/rates.ts`).

Read with: [connector.md](connector.md) (fees, spread, the curve, the largest packet),
[settlement.md](settlement.md) and [hubs.md](hubs.md) (holds, thresholds, hub moves).

## Everything in a payment's total

| Component | Who sets it | Default | In the quote? | Where it is booked | Measured | Label |
|---|---|---|---|---|---|---|
| Per-hop **fee** | each forwarding node's owner, ppm of what comes in | 0 | yes | forwarder's `<incoming ledger>:revenue/fees` | 1 % set on d5: **0.010101010 USD** on 1.0101 forwarded (D5); **0.14 XRP** on 14 XRP converted (D4-H) | source; runtime observation |
| **Spread** | converting node's owner, ppm of what goes out | 0 | yes | not booked alone: inside the net of `revenue/fx` and `expenses/fx` | 0.5 % set on d5 for D4-H; not separable from the curve in the books | source; runtime observation |
| **Inventory curve** | converting node's `k` (rebalancing) | 5 % | yes | inside the FX net | D4-1: **+12.6 % over spot** with fee and spread at 0; after the drain (F5): **quoted at 5.03 × spot**; at balance (D4-B): **about +0.26 %** over a 25 USD payment | source; runtime observation |
| **Quote margin** | the payer's STREAM (slippage 1 %) | 1 % | yes, as headroom | not spent: the payment sends only what delivers | quote 1.0101 × what the probe measured | source (`crates/dassie-stream/src/policy.rs`); runtime observation |
| **Hub operation fee** | the hub's rules | 0.00001 of the hub's asset per operation (starting terms) | **no** | each member's `hub-…:expenses/fees`, for its own holds, claims, deposits, withdrawals | d5 over the run: 0.00081 XRP and 0.00131 USD; d10: 0.00134 XRP | source (`crates/dassie-hub/src/founding/mod.rs`); runtime observation |
| **XRP Ledger fee** | the ledger | 10 drops (0.00001 XRP) per transaction | **no** | `xrpl-testnet-xrp+xrp:expenses/fees` of the node that sends | d5: 0.00003 XRP; d10: 0.00004 XRP | source (`LEDGER_BASE_FEE`, `crates/dassie-hub/src/rules.rs`); runtime observation |
| **Reserves** (not fees: locked capital) | the hub's rules | account 2, each hold 0.2 of the hub's asset | no | hub `reserve`; a hold's reserve shows as `equity/suspense` | d5: reserve 2 per hub; suspense −0.4 XRP (2 holds) and −0.6 USD (3 holds) | source (starting terms); runtime observation, inference for the suspense reading |

- *Runtime observation:* a quote is one figure, `debitAmount` for `receiveAmount`; neither the
  owner RPC nor the wallet's consent ("Up to XRP 63.57 in total …, fees and currency exchange
  included") shows the parts or the rate.
- *Inference:* hub and XRP Ledger fees are settlement costs of each node, paid per operation or
  transaction, never per payment; a payment's total, as quoted, is hop fees plus spread plus the
  curve. At these test values the settlement fees are four orders of magnitude below the curve's
  effect.

## What the converting node earned, and where it sits in its books

*Runtime observation* (d5's books at the end, [`books-final.txt`](../evidence/s5-1-logs/books-final.txt);
d5's `/debug/ledger` page, [`d5-02-debug-ledger-fx.jpg`](../evidence/s5-1-screenshots/d5-02-debug-ledger-fx.jpg)):

| Account on d5 | Balance | From |
|---|---|---|
| `hub-xrpl-testnet-xrp+xrp:revenue/fx` | 16.112830762 XRP | D4-1 (2.2528) and D4-H (13.86) |
| `hub-xrpl-testnet-dsusd+usd:expenses/fx` | 7.086974748 USD | D4-1 (1.0000) and D4-H (6.0870) |
| `hub-xrpl-testnet-xrp+xrp:revenue/fees` | 0.140000000 XRP | D4-H's 1 % fee on converting packets |
| `hub-xrpl-testnet-dsusd+usd:revenue/fees` | 0.010101010 USD | D5's 1 % fee on forwarding |
| `hub-…:expenses/fees`, `xrpl-…:expenses/fees` | 0.00084 XRP, 0.00131 USD | hub operations, XRP Ledger transactions |

- *Inference*, valued at the dev spot rate: FX net **+$0.97** on $7.09 delivered (13.7 %), fees
  **+$0.08**, settlement costs about $0.002. The books never state the FX gain: they hold XRP in
  and dollars out, and the figure depends on the rate it is valued at (*source:*
  `spec/areas/connector.md#fees-and-spread`, "can be negative").
- *Inference:* nearly all of it came from the curve, because d5 started unbalanced (about $500 of
  XRP against $100 of DSUSD) and every conversion took out the asset it lacked. A node that earns
  this way also drains itself: the same mechanism that earned 12.6 % on D4-1 stopped D4-H after
  $6.09 and priced F5 at five times spot.
- *Runtime observation* (D4-B, the second network, d5 balanced): one 25 USD payment booked
  50.383154117 XRP on `revenue/fx`, 0.508920746 XRP on `revenue/fees` and 25.000 USD on
  `expenses/fx`. At spot (*inference*): fee $0.254, FX net $0.192 (0.77 %), of which about $0.126
  is the 0.5 % spread and $0.066 the curve. Balanced, the node earns what its owner set; the curve
  adds little and costs the payer little.
- *Source:* a converting packet's fee, and the curve's gain, count toward no next hop's routing
  weight (`spec/areas/connector.md#fees-and-spread`). Only same-ledger forwarding fees (D5's
  0.0101 USD) weigh routes.

## Routes, and whether fees moved them

- *Runtime observation:* every packet of every payment took the one path the demo has:
  payer → d5 → payee. The parents and the school each peer with d5 alone.
- *Source:* fees earned weigh the draw among next hops that keep the packet's ledger, halving every
  hour, with 10 % of draws even; converting packets draw evenly
  (`spec/areas/connector.md#routing`).
- *Inference:* with one candidate per destination, a fee on d5 raises what payers pay and attracts
  nothing. Fees begin to shape routes only where two nodes can forward the same traffic on the
  same ledger; the demo has no such pair.

## The largest packet on each link

*Runtime observation* ([`links-all.txt`](../evidence/s5-1-logs/links-all.txt), every node's
whole packet trace, read with [`../harness/s5-1-books/links.ts`](../harness/s5-1-books/links.ts)):

| Link (at the node that records it) | Ledger in → out | Largest fulfilled in | Largest out | Rejects of note |
|---|---|---|---|---|
| d10 own payments → d5 | XRP hub | 0.1 XRP | 0.1 XRP | F08 ×41 (larger probes), T05 ×77, T04 ×66 |
| d8 own payments → d5 | DSUSD hub | $0.10 | $0.10 | F08 ×3, T05 ×1, T04 ×4 |
| d5 own payments → d6 | DSUSD hub | $0.10 | $0.10 | F08 ×3, T05 ×431, T04 ×286 (the 87 USD drain) |
| d5: d8 → d6 (forwarding) | DSUSD hub → DSUSD hub | $0.10 | $0.099 (less the 1 % fee) | T04 ×3 |
| d5: d10 → d6 (converting) | XRP hub → DSUSD hub | 0.1 XRP | $0.0444 | F99 ×970 from d6 (rate below the quote's), T04 ×4 |
| d6 receiving from d5 | DSUSD hub | $0.10 | — | F99 ×976 (its STREAM receiver's refusals) |

- *Source:* 0.1 XRP and $0.10 are fixed in the build, never converted; above them F08
  (`spec/areas/connector.md#the-largest-packet`). *Runtime observation:* exactly those values on
  every link; F08 appeared only at the payers' own nodes, where STREAM probes with oversized
  packets to learn the limit.
- *Runtime observation:* a converted packet leaves well below the outgoing ledger's limit (0.1 XRP
  became at most $0.0444), so on the DSUSD side a payment from XRP takes more, smaller packets
  than the same payment from DSUSD.

## Money in flight

- *Source:* at most 2.5 `P` per peer, per method, each way (`IN_FLIGHT_PACKETS` = 2 plus half);
  past it T05 (`spec/areas/connector.md#money-in-flight-with-a-peer`).
- *Runtime observation:* T05 at every payer's own node during every larger payment (431 during
  d5's 87 USD drain). The most money in flight measured from the traces' millisecond times:
  **2.08 `P`** on d5's forwarding link d8 → d6, 0.89 `P` (in dollars) on its converting link, and
  up to 4 `P` on the payers' own outgoing links. The last is an upper bound: packets that resolve
  and arrive within the same millisecond are counted as overlapping. **Not confirmed or refuted by
  measurement**; the T05 refusals show the cap acting.

## Hub accounts: floor, ceiling, balance

*Runtime observation* (`getHubStatus` on every member at the start and the end,
[`books-0.txt`](../evidence/s5-1-logs/books-0.txt), [`books-final.txt`](../evidence/s5-1-logs/books-final.txt)):

| Member, hub | Floor | Ceiling | Start: balance + reserve + own holds (+ hold reserves) | End: balance | Deposited / withdrawn over the run |
|---|---|---|---|---|---|
| d5, XRP hub | 90 XRP | 110 XRP | 96.65 + 2 + 0.95 (+0.4) = **100.0** | 102.85 | 100 / **10.05** (withdrew above the ceiling after D4 brought in XRP) |
| d5, DSUSD hub | 90 | 110 | 95.97 + 2 + 1.425 (+0.6) = **100.0** | **1.57** (drained) | 100 / 0 (its owner book held no DSUSD to deposit) |
| d6, DSUSD hub | 90 | 110 | 97.09 + 2 + 0.71 (+0.2) = 100.0 | 97.09 | 100 / **95.08** (withdrew after receiving the drain) |
| d10, XRP hub | 90 | 110 | 97.32 + 2 + 0.475 (+0.2) = 100.0 | 97.18 | **418.29 / 302.04** (raised for waiting payments, then returned) |
| d7, d8, d9 | 90 | 110 | 100.0 each | 96.2–97.3 | 100 / 0 |

- **"A hub account is kept at about 1,000 largest packets": confirmed.** Every member
  opened with 100 = 1,000 `P`; the floor is 900 `P` and the ceiling 1,100 `P`, a tenth either way
  (*runtime observation*; *source:* `spec/areas/hubs.md#in-the-node`). What is kept near the target
  counts the balance, the account reserve, the node's own holds and (by the arithmetic above) the
  holds' reserves (*inference*).
- *Runtime observation:* hub moves to and from the XRP Ledger happened, or failed to, three ways:
  above the ceiling (d5 XRP, d6 DSUSD), for payments waiting for funds (d10: 318 XRP in and 302 out
  beyond its first 100, during four cross-asset payments, two of which delivered nothing), and
  never below the floor without an owner book to draw on (d5 DSUSD).

## Liquidity each path needed

| Path | The payer's node | The forwarding or converting node | Label |
|---|---|---|---|
| Same asset, forwarded (D5, d8 → d5 → d6) | the debit on its hub ledger | working capital on the outgoing link: it paid d6 before d8's settlement arrived (its own DSUSD fell 0.47 while it earned 0.0101); net change: the fee | runtime observation; inference |
| Cross-asset, converted (D4, d10 → d5 → d6) | the debit in XRP, moved into its hub from its owner book as needed | **the outgoing asset on the outgoing ledger** (DSUSD in its DSUSD hub account), and a curve that the payment does not push past the quote's 1 % margin; XRP arrives and is withdrawn above the ceiling | runtime observation; source (`spec/areas/connector.md#inventory-pricing`) |
| Cross-asset, balanced (D4-B, 25 USD) | 50.89 XRP; it deposited 49.59 XRP into its hub for it | 25 USD of DSUSD on the outgoing ledger, refilled by a **deposit of 20.88 DSUSD from its owner book** during the payment; it withdrew 45.2 XRP above the ceiling; the rate moved 0.26 % | runtime observation |
| Cross-asset, drained (F5) | as D4; it still raised its hub deposit for the quoted debit | none left to price within reach: quoted at 5 × spot, every packet refused by the receiver, failed after 10 minutes | runtime observation |

*Runtime observation and inference:* the first limit a converting node hit was its **price**, not
its balance. D4-H stopped with 88 DSUSD still in d5's hub, after converting 6.5 % of d5's DSUSD
(about 1 % of d5's total value), because the curve moved more than the quote allowed. Near the
target, a packet's impact is about `4k` times its share of the node's value (*source:*
`spec/areas/connector.md#inventory-pricing`), so with `k` = 5 % one payment can be about 5 % of the
node's total value before a 1 % margin is used up (*inference*). *Runtime observation* at balance
(D4-B): d5 held about $1,000 in all, half in each asset; a 25 USD payment (2.5 % of its value)
moved the rate 0.26 % by its middle and completed.

*Runtime observation* (phase 5 gate, `../evidence/s5-4-gate.md`, the patched demo with d5 balanced
from the start): 25 USD from d10's XRP to the school's DSUSD paid on two fresh networks (50.130
XRP, 27 s each); a second 25 USD right after the first paid too, quoted 0.5 % dearer (50.764 XRP
against 50.509). **A single 50 USD payment failed** both as the first conversion on a fresh
network (49.40 USD delivered) and after a 25 USD one (48.31 USD delivered): the school's node
refused the later packets with F99, as their rate fell short of the quote's, and the payer's node
ended the payment at its 10-minute deadline ("the payment's packets kept failing, some arriving
short of its rate"). So the inference above holds at its edge: 2.5 % of d5's value per payment
passes, 5 % does not. **The demo uses at most 25 USD per cross-asset payment** (*inference* from
these runs; two in a row passed, more were not tried).

## Exposure to peers

- *Source:* a node's exposure to a peer is the credit it extends, its own hold toward the peer
  plus settlements to it on the way, plus what is in flight (at most 2.5 `P` each way), plus a
  hub peering's losses ([`settlement.md`](settlement.md#credit-is-the-hold)).
- *Runtime observation:* d5's holds toward each peer started at **0.475 (4.75 `P`)**, the amount
  kept spendable per peering; toward d6 it rose to **0.876 USD (8.8 `P`)** during D4-H, by
  settlements, and ended at 0.80. At the end d5 extended 0.95 XRP to its two XRP peers and 1.75 USD
  to its three DSUSD peers, and its peers' holds toward it, what d5 can claim, were 1.10 XRP and
  1.81 USD (`paying` and `taking` in `books-final.txt`).
- *Inference:* per peering per method, d5's exposure in this run stayed under about 11 `P`
  (8.8 `P` of hold plus 2.5 `P` in flight): about 1.1 XRP or $1.10 per peer. It grows with the
  number of peerings, not with the amount paid through them, since settlement keeps it there.

## The capital a core node needs per hub

*Inference* from the measurements above and the hub rules; not a recommendation:

- **In the hub:** the target, **1,000 `P`** (100 XRP or $100), which already includes the account
  reserve (20 `P`), each hold's reserve (2 `P`) and the holds toward peers (4.75 `P` each to start,
  at most 50 `P` in all, *source:* [`settlement.md`](settlement.md#when-a-node-asks-and-how-much-it-pays)).
- **Beside the hub, on the node's own XRP Ledger account:** enough to refill from the floor to the
  target at least once (**100 `P`** a time), and for an XRP hub the XRP Ledger's own account reserve
  (not measured: the fake ledger). d5 had **no DSUSD on its owner book**, so its DSUSD hub could not
  be refilled at all; that is what made F5 permanent in this run.
- **For a node that converts:** inventory of **each** asset sized to the largest payment it should
  carry and kept near balance in value, since the curve, not the balance, limits a payment first:
  at d5's start (about 5:1 in value) a $25 payment failed after $6.09; with 500 DSUSD against
  about 1,000 XRP (equal at the dev rate, 400 DSUSD of it outside the hub) the same payment paid
  (*runtime observation*, D4 and D4-B).
- **Together, for the demo's Kidgarten node with two hubs:** at least 2 × (1,000 + 100) `P`, that
  is 110 XRP and $110, plus whatever balanced inventory its conversions need. The demo's d5 had
  1,000 XRP and $100: ample XRP, too few dollars, and none outside the hub. Given $500 of DSUSD
  (minted by the fake ledger for the test), it carried the trip's 25 USD cross-asset payment. The
  demo's scenario patch now mints d5 500 DSUSD from the start, and on it, with the default fee and
  spread of 0, the same payment cost 50.130 XRP, 0.26 % over spot (*runtime observation*, D4-P in
  [`s5-1-d4-balanced.md`](../evidence/s5-1-d4-balanced.md)).

## Open

- A route with a second forwarder, to see fees weigh the draw (needs another scenario).
- How many 25 USD cross-asset payments a balanced converter carries in a row before its curve
  outruns the quote's margin again (two passed at the phase 5 gate).
- Money in flight measured exactly, rather than from millisecond times.
- The XRP Ledger account reserve and real fees on the public testnet (the fake ledger here).
