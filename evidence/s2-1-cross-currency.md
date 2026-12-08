# S2.1 run log: `cross-currency`

One payment from a node holding dollars to a node holding XRP, converted by the node between
them. Labels: **runtime observation** unless marked *source* or *inference*.

**Revision.** Dassie `610efe75`, 8 Dec 2026, macOS. Commands:
[`../notes/running-the-dev-network.md`](../notes/running-the-dev-network.md).

## Setup

- **Command (runtime observation):**
  `node --run dev -- --scenario cross-currency --state-dir <state> --port-offset 20000 --no-proxy --headless`.
  The log said "cross-currency founds its hub on a new fake ledger … its nodes start from scratch"
  and "starting cross-currency from scratch"; it was ready (`info cross-currency is running`)
  about 90 s after the command, with the node, wallet and dashboard already built.
- **Scenario (source:** `scenarios.ts`, `cross-currency`; `spec/areas/dev.md#scenarios`):** d1
  dollars on the stub with unlimited trust; d2 stub plus an owner book of XRP plus the hub's
  scheme, so it converts; d3 XRP in the hub; d4–d7 validate the hub (d4 is the sponsor). d1 and d2
  are the bootstrap nodes. d1 and d3 share no scheme and never peer.
- **Fake ledger (runtime observation):** `ws://127.0.0.1:30200` (10200 + offset); the d4–d7 logs
  `following the hubs' escrows`.
- **Warning at start (runtime observation):** d4–d7 logged, at WARN, "the hub's escrow is not set
  up as its rules say: no deposits are credited". It came before the hub was founded; the members
  then joined with 100 XRP each. Not investigated further.

## Before the payment (runtime observation)

- Dashboard graph (`s2-1-screenshots/cross-currency-dashboard.jpg`): d1 — d2 — d3 joined by lines;
  d4–d7 drawn without lines.
- d2 `status`: peers d3 (`hub-xrpl-testnet-xrp`, credit 0.475 XRP) and d1 (`stub`, credit
  1000000000 USD); balances 100 USD and 999.99997 XRP; hub account 97.32498 XRP, "4 of 4
  validators answering". d3: one peer (d2) over the hub, balance 999.99997 XRP, hub account
  97.32498 XRP.

## The payment

d1's wallet (`https://d1.localhost:25001/`) paid `$d3.localhost:25003`.

| Step | What the wallet showed |
|---|---|
| Recipient | `d3 ($d3.localhost:25003)`, **currency XRP** |
| Review | from USD; you send $0.4810; they receive XRP 1.00; "Good for 6 more minutes" |
| After Send | **Sent**, XRP 1.0000 delivered, "You paid $0.4761", 5:42:38 → 5:42:39 PM |

Screenshot: `s2-1-screenshots/cross-currency-d1-payment-sent.jpg`. The quote ($0.4810) is above
what was paid ($0.4761, i.e. 0.47619048 USD).

## What moved (runtime observation, `dassie status` afterwards)

| Node | Before | After | Peer line |
|---|---|---|---|
| d1 | 100 USD | 99.52380952 USD | stub peer d2: "the node owes 0.47619048 USD" |
| d2 | 100 USD; 999.99997 XRP; hub account 97.79998 XRP | 100.47619048 USD; 998.999949999 XRP; hub-ledger 96.799959999 XRP | owed 0.47619048 USD by d1 on the stub; hub peer d3: "credit 0.787499 XRP, owes the node 0.312498999 XRP" |
| d3 | 999.99997 XRP; hub ledger 97.79998 XRP | 1000.999930001 XRP; hub ledger 98.799940001 XRP | hub peer d2: "the node owes 0.312498999 XRP" |

- **Who converted (runtime observation):** d2. It took 0.47619048 USD in on the stub and gave
  1 XRP out in the hub (its hub balance fell by about 1.0, d3's rose by about 1.0). d1 never
  held or saw XRP.
- **Implied rate (inference from the figures):** 1 XRP ≈ $0.4762, the dev scenario's rate;
  the review's $0.4810 is about 1 % above it. No fee or spread was set (*source:* defaults of 0;
  `spec/areas/connector.md#fees-and-spread`), so the difference between quote and paid is
  inference, not measured: it may be the quote's safety margin.
- **Settlement (runtime observation, with care):** the stub leg settled nothing: d1 and d2 stayed
  as a debt on the stub peer account, as in the simple scenarios. The XRP leg ran over the hub,
  which is a real hub on the fake ledger: d3's `status` reported "settlements 1 delivered, 3
  applied, 3 requested", and the hub peer accounts show a net owed 0.312… XRP. This session did not
  trace those hub settlements; **do not read them as proof of how hub settlement works.** They
  are inside a fake XRP Ledger, with test money.
- **Odd figures not explained:** d2's `status` showed "1 expired" Prepare among 21; its stub peer
  link counted "1 failed" request.

## Stopping

`kill -TERM $(cat <state>/dev.pid)`: `stopping…`, all 7 nodes and the fake ledger gone.
