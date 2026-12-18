# Cross-asset payment size: why a single 50 USD payment fails

Date: 2026-12-18 · Dassie `610efe75` with the demo patches (the run-through's build) · scenario
`kidgarten-demo`, four fresh networks

The question: earlier runs found that a single 50 USD payment from XRP into the school's dollars
fails, while 25 USD passes (`s5-4-gate.md`). Was that a one-off, or a limit, and what sets the
limit? Labels: **source** (Dassie spec, paths relative to its repository), **runtime observation**
(the logs in [`s18dec-cross-asset-size/`](s18dec-cross-asset-size/)), **inference**.

## Setup

- Four networks, each from a new state directory, each reporting `kidgarten-demo is running` and,
  on d5, `peers: 5` with both hubs `4 of 4 validators answering`, before anything was paid
  (*runtime observation*). Kidgarten's node d5 starts with 999.99994 XRP and 499.99996 DSUSD,
  about $1,000 at the dev rate of 2 XRP a dollar.
- **The payer is d7, the association's node, not a parent's node.** Port 443 is held by Docker on
  this machine, so the forwarder a parent's node needs to quote (`../harness/dev-443-forwarder/`)
  could not start, and d10's quotes were refused with 401. d7 is a core node with its own name,
  holds XRP in the XRP hub, and its payment to the school takes the same conversion at d5 that
  d10's did: d7 → d5 (XRP hub) → d6 (DSUSD hub) (*runtime observation*, the route in each log).
  *Inference:* the conversion is d5's, so the payer does not change the result. Network A
  reproduced the earlier d10 failure to the same figures.
- Each payment: `opay.ts` (quote, then pay, as d7's owner) to `https://d6.localhost:<port>/pay/dsusd`
  from `hub-xrpl-testnet-xrp+xrp`, with hub balances read every 10 s and the per-link packet counts
  afterwards (`../harness/s5-1-books/`, plus a small balance watcher).
- **k** is d5's rebalancing factor: how far its inventory moves its rate from spot (5 % by default).
  It can be set by the owner (`setPeerSettings`, `rebalancePpm`) (*source:*
  `spec/areas/connector.md#inventory-pricing`).

## Results

| Network | d5's k | Payment (in order) | Quoted debit | Sent | Delivered | Time | Result |
|---|---|---|---|---|---|---|---|
| A | 5 % | 50 USD, first | 101.018385 XRP | 99.300000 | 49.398253 USD | 600.9 s | **failed** at the deadline |
| B | **0** | 50 USD, first | 101.010101 | 100.000000 | 50.000000 | 56.1 s | **completed** |
| B | 0 | 75 USD | 151.515152 | 150.000000 | 75.000000 | 82.1 s | **completed** |
| B | 0 | 100 USD | 202.020202 | 200.000000 | 100.000000 | 111.2 s | **completed** |
| C | 5 % | 75 USD, first | 151.527577 | 99.300000 | 49.398218 | 600.9 s | **failed** at the deadline, at the same point as A |
| D | 5 % | 40 USD, first | 80.814708 | 80.330597 | 40.000000 | 42.1 s | **completed** |
| D | 5 % | 25 USD | 50.920049 | 50.542002 | 25.000000 | 27.1 s | **completed** |
| D | 5 % | 25 USD | 51.186237 | 50.811287 | 25.000000 | 27.1 s | **completed** |
| D | 5 % | 40 USD | 82.343625 | 81.896627 | 40.000000 | 44.1 s | **completed** |

*Runtime observation.* A's failure read: "the payment ran out of time: the payment's packets kept
failing, some arriving short of its rate", the same words and, to the micro-dollar, the same
amounts as network C of the 13 December gate (`s5-4-gate.md`: 99.300000 XRP sent, 49.398254 USD
delivered). On A the school's node refused 460 packets **F99** and d5 refused 18 **T04**. The
payments that completed had at most a few F99 (2 on B's 50, 2 on D's first 40).

C's 75 USD payment stopped moving after about a minute and failed at its deadline with the
same words as A's, at 99.300000 XRP sent and 49.398218 USD delivered.

**The logs.** Per payment, in [`s18dec-cross-asset-size/<network>/`](s18dec-cross-asset-size/):
`<label>.txt` (books of d7, d6 and d5 before and after, the quote, the payment every 10 s and its
end, the route), `<label>-hubs.txt` (hub balances every 10 s) and `<label>-links.txt` (packets and
reject codes per link). The link counts are for the whole network up to that point, not for the one
payment. `B/d5-set-k0.json` is the settings change; `*/d5-end.txt` d5's hubs and settings at the end.

## What this shows

- **It is not a one-off.** The same payment on a fresh network fails the same way, to the same
  amounts (*runtime observation*, A and the 13 December gate).
- **It is the pricing curve on Kidgarten's node.** With d5's k set to 0 and nothing else changed,
  50, 75 and 100 USD all completed in a row, each at exactly spot (100, 150 and 200 XRP sent)
  (*runtime observation*, B).
- **The wall is d5's, not the payment's.** A 50 and a 75 USD payment both stop at 99.3 XRP sent
  and 49.398 USD delivered (*runtime observation*, A and C). *Inference:* with k at 5 %, d5's rate
  falls about 1 % below spot once it has taken in about $50 of XRP and paid out about $50 of
  dollars (its weights `w = (1 − k) + k · target / share` go to about 0.9955 for XRP at a 55 % share
  and 1.0056 for DSUSD at 45 %, a rate of about 0.990 of spot). The quote leaves exactly 1 % of
  room (2.0204 XRP a dollar at spot 2, at every size), so the packets after that point arrive
  below the payment's rate and the receiver refuses them (F99).
- **The limit is per payment, not per network.** On D, 130 USD passed in four payments of 40, 25,
  25 and 40 (*runtime observation*). Each new quote starts from where the last payment left the
  curve, so it gets its own 1 % of room (*inference* from the quotes rising: 2.0204, 2.0368,
  2.0475 and 2.0586 XRP a dollar).
- **Payments in a row cost more.** The sent amount per dollar rose from 2.008 to 2.047 XRP over
  D's four payments: the parent pays up to about 2.4 % over spot once d5 is lopsided, until money
  flows the other way (*runtime observation*, D; *inference* for the reason, from the curve).
- **The quote does not price a payment's own effect on the curve.** It is linear in the amount
  (*runtime observation:* debit per dollar identical at 25, 40, 50, 75 and 100 USD on a fresh
  network). *Source:* each packet is priced at the curve after its own move
  (`spec/areas/connector.md#inventory-pricing`), so a large payment's later packets are priced
  worse than its first ones.

## What it means for the demo and the app

- *Inference:* the largest single cross-asset payment is set by **the converter's inventory**: about
  5 % of Kidgarten's node's value at k = 5 % and a 1 % quote margin, about $49 here. A Kidgarten
  node holding $10,000 would carry about $490 in one payment. "25 USD is the safe size" holds for
  this demo's $1,000 node, not in general.
- *Inference:* an app can (a) split a large contribution into payments below the limit, as D's
  sequence did, (b) run the converter with more inventory, or (c) its operator can lower k, at the
  cost of its node's balance drifting further before the price pulls it back.
- Not tried: a larger inventory for d5 (the scenario's XRP comes from a fixed faucet amount, so only
  its dollars can be raised without changing Dassie, and d5 would then start lopsided); a parent's
  node as payer (port 443); a k between 0 and 5 %.
