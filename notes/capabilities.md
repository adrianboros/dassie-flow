# What Dassie does, and what the demo shows of it

A status table of the Dassie capabilities this project relies on, after Phase 5 (13 Dec 2026). It
takes the capability list of the phase 2 gate (`../evidence/s2-3-gate.md`, rows C1–C11, where each
row's source is given) and adds what the demo network has shown since. Dassie `610efe75` with the
three patches in `../patches/`, on the local `kidgarten-demo` network only, with test assets on
Dassie's fake XRP Ledger.

**Statuses.** *Shown in demo*: a demo scenario on `kidgarten-demo` did it and its evidence file
records the run (runtime observation). *Seen running*: a run in this repository shows it, but not
as part of a demo scenario. *Source only*: Dassie's spec or code says it and no run here shows it.
Each row names its evidence; anything beyond it is marked *inference*.

## Capabilities

| # | Capability | Status | Shown by | Not shown |
|---|---|---|---|---|
| C1 | **Self-owned nodes:** each node has its own keys; the owner consents in their own node | **Shown in demo** (consent in the payer's own wallet; answers signed by each node's key) | D3 twice: the parent approved in its own periphery wallet and, once, the Kidgarten node in its own (`../evidence/s5-4-gate.md`); D7 twice: every answer of a parent's node signed by that node's key (`s5-3-d7.md`, `s5-4-gate.md`) | no passphrase was set or restored: dev nodes take keys by slot and log in from the dev dashboard |
| C2 | **Peer-to-peer network:** bilateral peerings and books, no consensus between nodes | **Shown in demo** (peerings, bilateral books) | the demo's five peerings of d5 (`demo-network.md`); settlement between each pair in D6 (`s5-2-d6.md`, `s5-4-gate.md`) | peer counts and discovery beyond one bootstrap node |
| C3 | **Core and periphery:** a periphery node reaches the network through uplinks and forwards nothing | **Shown in demo** | every D3, D4 and D6 payment came from the periphery node d10 through its uplink d5 (`s5-4-gate.md`); the parents appear in no route but their own (`s3-2-gate.md`) | promotion to core (dev scenarios name core nodes) |
| C4 | **Multi-hop routing**, next hop drawn by fees earned | **Shown in demo** for multi-hop (payer → d5 → payee); fee weighting **source only** | routes recorded for D4 and D5 (`s5-1-d4.md`, `s5-1-d5.md`, `s5-4-logs/*/d4-25.txt`, `d5-1.txt`) | the demo has one path per destination, so fees cannot weigh a choice (`node-economics.md`) |
| C5 | **Fees and spread** set by the owner; the inventory curve | **Shown in demo** | D5 three times: a 1 % fee on d5 booked 0.010101010 USD on `revenue/fees` (`s5-1-d5.md`, `s5-4-gate.md`); spread and curve in D4 (`s5-1-d4-balanced.md`, `node-economics.md`) | the spread is never booked apart from the curve |
| C6 | **Cross-currency payments** by a node holding two assets | **Shown in demo**, with a size limit | D4: a parent's XRP to the school's DSUSD, 25 USD paid from a balanced start on five fresh networks, once twice in a row (`s5-1-d4-balanced.md`, `s5-4-gate.md`); D3's school leg converted twice, at d5 and d6 (`s5-4-gate.md`, Q16) | a single payment of 50 USD from a balanced start failed at 48–49 USD delivered: the quote does not price the payment's own effect on the curve (`s5-4-gate.md`); F5's drained node (`s5-1-f5.md`) |
| C7 | **Settlement hubs:** peers settle only over hubs; the node keeps its hub account near a target | **Shown in demo** for settlement requests, hub operations, the node's deposits and withdrawals and their XRP Ledger transactions; the escrow's guarantees **source only** | D6 four times (`s5-2-d6.md`, `s5-4-gate.md`): requests from the first 0.1 XRP payments, a deposit at the start of a 30 XRP payment, withdrawals near the ceiling, one XRP Ledger transaction per move | a stopped validator, a hub failure, the walk-away bound, the DSUSD hub's own moves; all on the fake ledger |
| C8 | **Liquidity and market making:** swaps between peers, a market maker between hubs | **Seen running** for a node refilling its hub from its own book and for a drained node (F5); swaps **source only** | `s5-1-d4-balanced.md` (d5 refilled its DSUSD hub during D4), `s5-1-f5.md` | no swap and no market maker ran |
| C9 | **Front doors:** periphery nodes under a domain; answers signed by the node | **Shown in demo** for node-ID addresses and signatures | D7 on three networks: an Open Payments client resolved all five parent addresses, every answer verified against the node's key, four forgeries refused by the verifier (`s5-3-d7.md`, `s5-4-gate.md`) | names (`<name>.<domain>`); a plain Open Payments client does not check the signatures (`s5-3-d7.md`) |
| C10 | **Open Payments served by every node** | **Shown in demo** | D1, D2, D10 and F1–F4 through the harness (`s4-3-*.md`); D3 and F3 (`s5-2-*.md`, `s5-4-gate.md`) | a grant made before a partial payment is not usable for the remainder (owner question Q13 in `../harness/OPEN_QUESTIONS.md`) |
| C11 | **Packetised payments (STREAM):** packets of at most 0.1 XRP or $0.10; money in flight capped | **Shown in demo** for the largest packet; the in-flight cap **seen running** in part | 506 packets for one 25 USD payment (`s5-4-logs/A/d4-25.txt`); T05 refusals at the payer (`node-economics.md`) | the cap's exact size from millisecond traces |

## Demo scenarios

| ID | Scenario | Status after Phase 5 | Evidence |
|---|---|---|---|
| D1 | Direct payment | passed (phase 4 gate) | `s4-3-d1.md` |
| D2 | Group collection | passed (phase 4 gate) | `s4-3-d2.md` |
| D3 | Split payment, one leg failed | **passed twice from clean** | `s5-2-d3.md`, `s5-4-gate.md` |
| D4 | Cross-asset contribution | **passed twice from clean at 25 USD**; 50 USD fails | `s5-1-*.md`, `s5-4-gate.md` |
| D5 | Routing and fees | **passed twice from clean** | `s5-1-d5.md`, `s5-4-gate.md` |
| D6 | Settlement over hubs | **passed twice from clean**, and once more with the XRP Ledger side | `s5-2-d6.md`, `s5-4-gate.md` |
| D7 | Front door | **passed twice from clean** | `s5-3-d7.md`, `s5-4-gate.md` |
| D8 | Independence | not run yet (phase 6); the front door's domain change was tried in D7 | `s5-3-d7.md` |
| D9 | Failure, the Kidgarten node down | not run yet (phase 6) | |
| D10 | Fundraiser with target | passed (phase 4 gate) | `s4-3-d10.md` |

Every run was on a local network (owner decision: no public testnet run). Evidence paths are
relative to `../evidence/`.
