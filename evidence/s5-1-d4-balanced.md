# S5.1 — D4 again at 25 USD, with the Kidgarten node's inventory balanced

Date: 2026-12-12 · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with the three patches in
`../patches/` · a **new** `kidgarten-demo` network (fresh state directory, port offset 27000, the
port-443 forwarder) · Harness `harness/orchestrator` (`ORCH_PORT=4453`) · the desktop app's
browser pane.

Labels: *source* (Dassie paths at the pin), *inference*, *runtime observation* (logs
`s5-1-logs/balanced-*`, screenshots `s5-1-screenshots/d4b-*`). Times UTC. Test money only: the
DSUSD below was minted by Dassie's fake XRP Ledger, and none of it has a real-money meaning.

This repeats D4-H of [`s5-1-d4.md`](s5-1-d4.md), which failed after 6.09 of 25 USD because d5
held about $500 of XRP against $100 of DSUSD. The one change: d5 was given balanced inventory
before the payment.

## Verdict

**Paid.** Parent 3 (d10) paid the school (d6) **25.000000000 USD** for **50.892074863 XRP** in
**26.9 s**, from the harness screens, with the same fee (1 %) and spread (0.5 %) on d5 as D4-H.
The harness showed **paid**: "The collector's wallet confirmed 25.00 USD"
([`d4b-h-02-paid.jpg`](s5-1-screenshots/d4b-h-02-paid.jpg)). Route as before: d10 → **d5
converts** (XRP hub ledger → DSUSD hub ledger) → d6, 513 packets fulfilled (*runtime
observation:* [`balanced-d4b-route.txt`](s5-1-logs/balanced-d4b-route.txt)).

| | D4-H (unbalanced, earlier network) | D4-B (balanced) | Label |
|---|---|---|---|
| d5's holdings before | ~1,000 XRP ($500), 100 DSUSD, 0 DSUSD on its owner book | ~1,000 XRP ($500), **500 DSUSD** (400 on its owner book) | runtime observation |
| Quote for 25 USD | 57.794430897 XRP (2.3118 XRP/USD) | **51.275724647 XRP (2.0510 XRP/USD)** | runtime observation |
| Consent shown to the parent | up to XRP 63.57 | **up to XRP 56.40** | runtime observation (screenshots) |
| Outcome | failed at 10 min; 6.087 USD delivered for 14 XRP | **completed in 26.9 s; 25.000 USD for 50.892 XRP** | runtime observation |
| Paid per USD | — | 2.0357 XRP, **+1.78 % over the dev spot** (2 XRP/USD) | runtime observation; source for spot (`apps/dev/src/rates.ts`) |

## How d5 was balanced

- At 13:12:03 the fake ledger's DSUSD issuer minted **400 DSUSD** to d5's own XRP Ledger account
  (`rPHJiB5m…`, from d5's `listLedgers`), with the dev environment's issuer endpoint
  (`POST https://localhost:37201/tokens/mint`, `{"token":"DSUSD","destination":…,"value":"400"}`;
  *source:* `crates/dassie-node/src/fake_ledger.rs`, `issuer_request`, and `askIssuer` in
  `apps/dev/src/fake_ledger.ts`). It answered `{"queued":true}`; seconds later d5's status read
  **999.99994 XRP, 499.99996 DSUSD**, with 400 DSUSD on `xrpl-testnet-dsusd+usd`
  (*runtime observation:* [`balanced-mint.txt`](s5-1-logs/balanced-mint.txt)).
- Nothing in Dassie changed for this run. **Since then** `../patches/demo-scenario.patch` mints d5
  500 DSUSD from the start (`mint.byNode`, see `../notes/demo-network.md`); a fresh start with the
  changed patch showed d5 with 499.99996 DSUSD, 400 of it on its owner book, the same state as
  this run's (*runtime observation:*
  [`patched-mint-status.txt`](s5-1-logs/patched-mint-status.txt)). No payment was made on that
  start.
- At the dev rate the two assets are now equal in value, so d5's inventory curve sits at its
  target: weights 1 and 1, conversion at spot (*source:* `spec/areas/connector.md#inventory-pricing`).

## Quotes at balance

*Runtime observation* ([`balanced-quotes-balanced.txt`](s5-1-logs/balanced-quotes-balanced.txt)),
d10 quoting d6's `/pay/dsusd` from `hub-xrpl-testnet-xrp+xrp`, nothing paid:

| d5's settings | 1 USD | 25 USD | XRP per USD |
|---|---|---|---|
| fee 0, spread 0 (defaults) | 2.020367691 | 50.509192259 | **2.0204** = spot × 1.0101 (STREAM's margin only) |
| fee 10,000 ppm, spread 5,000 ppm | 2.051028986 | 51.275724647 | **2.0510** = spot × 1.0101 / (0.99 × 0.995) |

- *Runtime observation:* the quote for 25 USD is exactly 25 times the quote for 1 USD. *Inference:*
  the quote prices the route's rate now, from a probe, and not the payment's own effect on the
  converting node's curve; the 1 % margin is all that covers that effect. At balance that was
  enough; in D4-H it was not.

## The payment

| # | What happened | Evidence |
|---|---|---|
| 1 | `/pay/o-trip-f03`: 25.00 USD due; *Review and pay*: attempt `att-c0XiZi8N6KY`, incoming payment at d6 | [`balanced-record.jsonl`](s5-1-logs/balanced-record.jsonl) |
| 2 | d10's wallet: "Up to **XRP 56.40** in total from your XRP wallet, fees and currency exchange included … They receive $ 25.00". Approved | [`d4b-h-01-consent-balanced.jpg`](s5-1-screenshots/d4b-h-01-consent-balanced.jpg) |
| 3 | Back to the harness by the wallet's "Back to localhost:4453" link; one outgoing payment, debit 51.275724647 XRP, created 13:12:52.221 | [`balanced-d4b-outgoing.json`](s5-1-logs/balanced-d4b-outgoing.json) |
| 4 | 13:12:52.223–13:13:19.124: 513 packets fulfilled at d6. Delivered per 0.1 XRP: **0.049248050 USD** at first, 0.049122063 half-way; the quote required at least 0.0487558 | d6's packet trace (summarised here) |
| 5 | 13:13:19.126: `completed`, sent 50.892074863 XRP, delivered 25.000000000 USD | same |
| 6 | Harness: **paid**, 0.00 USD still to pay, "The collector's wallet confirmed 25.00 USD. Both guardians see the same." | [`d4b-h-02-paid.jpg`](s5-1-screenshots/d4b-h-02-paid.jpg) |

- *Runtime observation:* the rate moved 0.26 % between the first packet and the middle of the
  payment, a quarter of the quote's margin. In D4-H the same margin was gone after 6.09 USD.
- *Runtime observation:* on the way, 11 packets got T04 at d5 and 164 T04 and 251 T05 at d10
  (room and money in flight), each sent again by STREAM; 2 F99 were the quote's probes; 3 F08 at
  d10 were STREAM learning the largest packet ([`balanced-d4b-route.txt`](s5-1-logs/balanced-d4b-route.txt)).

## Where the spread and the fee were booked, and every part of the total

*Runtime observation*, d5's books before and after
([`balanced-d4b-books-before.txt`](s5-1-logs/balanced-d4b-books-before.txt),
[`balanced-d4b-books-after.txt`](s5-1-logs/balanced-d4b-books-after.txt)):

| Account on d5 | Change |
|---|---|
| `hub-xrpl-testnet-xrp+xrp:revenue/fx` | +50.383154117 XRP |
| `hub-xrpl-testnet-xrp+xrp:revenue/fees` | **+0.508920746 XRP** (1 % of the 50.892 XRP in) |
| `hub-xrpl-testnet-dsusd+usd:expenses/fx` | +25.000000000 USD |

| Part of the 50.892 XRP paid | XRP | At spot | Label |
|---|---|---|---|
| Delivered value at spot | 50.000 | $25.000 | inference (valued at the dev rate) |
| d5's fee (1 %), booked on `revenue/fees` | 0.509 | $0.254 | runtime observation |
| d5's spread (0.5 %) and curve, together the FX net | 0.383 | $0.192 (0.77 % of the delivered amount) | runtime observation (books); inference (value) |
| of which the spread, from its definition | ≈ 0.251 | ≈ $0.126 | inference (`spec/areas/connector.md#fees-and-spread`) |
| of which the curve, the rest | ≈ 0.132 | ≈ $0.066 (0.26 %) | inference |
| Hub operation and XRP Ledger fees | not in the total | 0.00001 per operation or transaction, booked by each node for its own settlement | source and runtime observation, as in [`s5-1-d4.md`](s5-1-d4.md#settlement-costs-seen-during-d4) |

Compare D4-H's FX net of 13.9 % on what it delivered, almost all curve (*runtime observation and
inference*, [`s5-1-d4.md`](s5-1-d4.md#what-d5-booked-for-d4-h)).

## Liquidity the path needed, and the hub moves it caused

*Runtime observation* (hub accounts before and after, same files; d5's status
[`balanced-d5-status-after.txt`](s5-1-logs/balanced-d5-status-after.txt)):

- **d5's DSUSD hub account deposited 20.880833 DSUSD from its owner book** during the payment
  (`deposited` 100 → 120.880833), which it could not do in the first network, where its owner book
  held no DSUSD. It ended at a balance of 91.64 with 379.12 DSUSD left on its owner book.
- **d5's XRP hub account withdrew 45.19878 XRP** to its owner book, above the ceiling, as the XRP
  came in.
- **d10's XRP hub account deposited 49.588245 XRP** from its owner book for the payment.
- d5's hold toward d6 rose from 0.475 to 0.835 USD (8.4 largest packets) by settlements during the
  payment.
- *Inference:* each of these is an XRP Ledger transaction or a hub operation with its own small
  fee; one 25 USD cross-asset payment caused three hub moves across two hubs. What made the payment
  possible was the curve at its target, and DSUSD outside the hub to refill from.

## Harness note

The *Details* line still read "payer's side: sending, sent 0.00 USD" after the payment completed
(*runtime observation*): the same stale diagnostic as in F5 (H1 and the F5 note in
[`s5-1-f5.md`](s5-1-f5.md#f5-h-from-the-harness-screens)). The verdict and amounts on the screen
come from the collector's wallet and were right.

## Not done

- Further 25 USD payments in a row, to see after how many the curve outruns the margin again.
- The same payment with d5's fee and spread at 0 (quoted at 2.0204 XRP/USD, not paid).
