# S2.2 run log: `two-hubs`, and a payment across the hubs

An XRP hub and a DSUSD hub; a payment from a node that is in the XRP hub alone to a node that is in
the DSUSD hub alone. Labels: **source**, **inference**, **runtime observation** (this run).

**Revision.** Dassie `610efe75`, 8 Dec 2026, macOS, Node 26.13.0. Logs in
[`s2-2-logs/`](s2-2-logs/) (`two-hubs-*`), screenshots in [`s2-2-screenshots/`](s2-2-screenshots/)
(`two-hubs-*`).

## Setup

- **Command (runtime observation):**
  `DASSIE_LOG=debug node --run dev -- --scenario two-hubs --state-dir ~/dassie-dev/s2-2-two-hubs --port-offset 20000 --no-proxy --headless`.
  Same "start from scratch" lines as `hub`; `info two-hubs is running` came about 2 minutes after the
  command, and about a minute more passed before every member had its hub accounts and peers.
  [`s2-2-logs/two-hubs-run.log`](s2-2-logs/two-hubs-run.log) is the debug log with the per-request
  peer lines (`dassie::peer`, `hyper_util`, `quinn_proto`) removed: 5,894 lines became about 600.
- **Scenario (source:** `scenarios.ts`, `two-hubs`; `spec/areas/dev.md#scenarios`):** d1–d4 validate
  both hubs, d1 sponsors both. Members: **d5** XRP hub only; **d6, d7** both hubs, with the owner
  books of XRP and of DSUSD; **d8** DSUSD hub only (and the owner books of XRP and DSUSD). The
  bootstrap nodes are d6 and d7. The scenario mints each DSUSD holder 100 DSUSD.
- **Peerings (runtime observation, [`two-hubs-status-before.txt`](s2-2-logs/two-hubs-status-before.txt)):**
  d5 peers d6 and d7 (XRP hub). d6 peers d5 (XRP hub), d7 (both hubs), d8 (DSUSD hub). d7 peers d5
  (XRP), d6 (both), d8 (DSUSD). d8 peers d6 and d7 (DSUSD). d5 and d8 share no scheme and never
  peer (graph: `s2-2-screenshots/two-hubs-dashboard.jpg`).
- **Node IDs (runtime observation):** d5 `5pn3dttb…`, d6 `eudgrduec…`, d7 `2wubso2n…`, d8 `w6rppvwe…`
  (full IDs in the status files).

## Before (runtime observation)

| Node | XRP balance | DSUSD balance | XRP hub ledger | DSUSD hub ledger |
|---|---|---|---|---|
| d5 | 999.99996 | – | 97.59997 | – |
| d6 | 999.99994 | 99.99997 | 97.59997 | 97.59997 |
| d7 | 999.99994 | 99.99997 | 97.59997 | 97.59997 |
| d8 | 999.99998 | 99.99997 | – | 97.59997 |

## The payment

d5's wallet (`https://d5.localhost:25005/`) paid d8's pointer `$d8.localhost:25008`.

| Step | What the wallet showed (runtime observation) |
|---|---|
| Recipient | `d8 ($d8.localhost:25008)`, **currency XRP** (the wallet's default asset for d8, though d8 is in no XRP hub) |
| Review (the quote) | from XRP; you send **XRP 2.2732**; they receive **XRP 2.0000**; "Good for 6 more minutes" |
| After Send | **Sent**; **delivered XRP 2.0000**; "you paid **XRP 2.2514**"; 6:12:49 PM → 6:12:50 PM |

Screenshots: `two-hubs-d5-review.jpg`, `two-hubs-d5-payment-sent.jpg`, `two-hubs-d8-dashboard.jpg`.
The same 2 XRP between two nodes of one hub (the `hub` run) was quoted 2.0202; here the quote is
2.2732, 12.6 % above the delivered amount (**runtime observation**; **inference:** the difference is
the price of the conversion, which `hub` did not have).

d5's log (`two-hubs-payment-lines.txt`): "outgoing payment created … debit=2273200099" (the quote, in
1e-9 XRP) and, at the end, "outgoing payment finished … state=completed sent=2251411606" (2.2514 XRP).
d8's: "incoming payment completed", on ledger `xrpl-testnet-xrp+xrp`.

## Route (runtime observation)

- d5's routing table (`two-hubs-d5-routing.txt`): d6 and d7 at distance 1, **d8 at distance 2 via
  both d6 and d7**. The packets (d5 *Packets* debug page) had destination
  `test.das.<d8's ID>.stream-xrpl-testnet-xrp.<token>`, and left d5 on **both** of its peers
  (peer:0 and peer:1 in its table).
- So the route was **d5 → (d6 and d7) → d8**, split over both. Evidence it was both: after the payment d6
  and d7 each hold more XRP in the XRP hub and less DSUSD in the DSUSD hub (table below), and each
  peer line shows a debt in both directions.
- **Source:** a node with the hubs of two assets converts between their ledgers at its price table
  (`spec/areas/connector.md`, `spec/areas/dev.md#scenarios`, "Two hubs").

## Which node converted (runtime observation)

**d6 and d7 converted, each for a share of the one payment; d5 and d8 did not convert.**

| Node | XRP hub ledger | DSUSD hub ledger |
|---|---|---|
| d5 | 97.59997 → 95.348518394 (−2.2515) | – |
| d6 | 97.59997 → 98.651341558 (**+1.0514**) | 97.59997 → 97.132946238 (**−0.4670**) |
| d7 | 97.59997 → 98.799930048 (**+1.1999**) | 97.59997 → 97.066973762 (**−0.5330**) |
| d8 | – | 97.59997 → 98.59994 (**+0.99997**) |

- XRP in at d6 and d7 together 2.2513 (d5 sent 2.2514); DSUSD out together 1.0000 (d8 received
  0.99997). d6 carried 46.7 % and d7 53.3 % of the DSUSD (**inference:** the sender's streaming
  split the packets between its two routes by what each accepted).
- d6's *Packets* debug page, each row "peer:1 (d5) → peer:2 (d8)": **100,000,000 units in,
  44,403,501 … 44,431,969 out** for a full packet, then 51,176,715 → 22,725,866, 74,240 → 32,965, …;
  every row fulfilled, except two probes (F99, F02). That is about **0.444 DSUSD per XRP at the
  conversion**, creeping up by about 3 parts in 100,000 per packet. d5's own packet table showed
  the same amounts in and out (it converts nothing).
- **Quote vs delivered (runtime observation):** quote 2.2732 XRP for 2.0000 XRP; paid 2.2514 XRP;
  delivered 2.0000 XRP as the wallet counts it. **Inference:** 2.2514 XRP became about 1.0000 DSUSD at d6
  and d7 (0.444 per XRP), and d8 counted that 1.0000 DSUSD as 2.0000 XRP (0.5 per XRP): d8's
  wallet showed "Incoming payment completed XRP 2.00" while its XRP balance stayed 999.99998 and
  its DSUSD balance rose from 99.99997 to 100.99994. Which node applied the 0.5 for the XRP
  denomination, and with which table, was not traced.
- The peer lines afterwards show small balances still open on the credit lines (**runtime observation**,
  [`two-hubs-status-after.txt`](s2-2-logs/two-hubs-status-after.txt)): d5's lines read "owes the node
  0.0375 XRP" for d7 and "owes the node 0.1861 XRP" for d6, and d8's lines "the node owes 0.0975 USD" to
  d7 and "the node owes 0.1857 USD" to d6. The direction was not worked out against the credit
  mechanics; the settlements over the hubs ran during the payment (`dassie::settlement` lines in the log).

## Stopped

`kill -TERM` on `dev.pid`; `stopping…`; no dev process remained.
