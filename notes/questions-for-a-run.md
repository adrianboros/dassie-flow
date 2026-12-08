# Questions only a run can answer (network, connector, peer protocol, front doors)

Reading Dassie's spec at `610efe75` (see [network.md](network.md), [connector.md](connector.md),
[peer-protocol.md](peer-protocol.md), [front-doors.md](front-doors.md)) leaves these questions
open. Each names the Dassie dev scenario (`node --run dev --scenario <id>`, ids from
`apps/dev/src/scenario/scenarios.ts`) or the experiment that would answer it. Every answer becomes a
*runtime observation* with its log in `evidence/`.

| # | Question | Why the spec cannot settle it | Scenario or experiment that answers it |
|---|---|---|---|
| R1 | How many peers does each dev node end up with, and which are advertised, core or downlink? | Targets and caps are known (2 advertised, 8 core peerings); what a small network settles at depends on timing and offers | `two-nodes`, `six-nodes`, `periphery`: read the dashboard's peerings |
| R2 | Which route does a payment between two non-adjacent nodes take, and does it change from one payment to the next with all fees at 0? | The draw is random per packet among up to four first hops | `six-nodes` or `two-hubs`: send several payments, join each packet's hops by its condition in the nodes' packet traces or event logs |
| R3 | After one hop starts charging a fee, how many payments until it dominates the draw, and how long after it stops earning does traffic spread again? | Depends on traffic volume against the one-hour half-life and the 10 % even share | a network with two parallel first hops (a custom scenario, or `six-nodes` if its topology gives two), one with a non-zero fee |
| R4 | What does a cross-asset payment cost against spot, quote versus delivered amount, with fee and spread at 0 and the default `k` of 5 %? Where does the difference show in the converting node's books? | The curve depends on the node's holdings at the time | `cross-currency`, then `two-hubs` (a member in both hubs converts): compare the quote, delivered amount and the `revenue/fx`, `expenses/fx` accounts |
| R5 | With a non-zero fee, is it booked on `revenue/fees` of the forwarding node, and does a small packet pass free (fee rounds down)? | Arithmetic is known; booking and display need a run | `six-nodes` or the demo network: set a fee on one forwarding node |
| R6 | What does the payer see when the converting node lacks inventory on the outgoing ledger (T04), or has no fresh rate (T00)? | Error surfaces in STREAM and the wallet are not specified per case | `two-hubs` or `cross-currency`: drain one asset of the converting node; stop the dev rate source |
| R7 | How long does a $10 and a $100 payment take on a local network, given $0.10 packets and 2.5 packets in flight per link? | Duration depends on round-trip time and settlement pauses | any hub scenario: time payments of 100 and 1,000 packets |
| R8 | Does a core node's swap service start by itself between its two hubs, and with whom? | Depends on snapshots and the node's curve at the time | `peer-swaps`, `market-maker`, `two-hubs`: read swap status |
| R9 | Does a peer that stops settling get withdrawn after about 3 minutes, and how does it come back? | Timing in the dev environment's faster settings is not stated in the spec | a hub scenario where one node's hub account is left unfunded, or its scheme stopped |
| R10 | How does a client reach a periphery node through a front door on a local network: which hostname, which port, and is the answer signed by the node's key? | The dev front door is a test option, not a scenario; dev DNS is not described | the end-to-end test that starts a front door (`ScenarioOptions.frontDoor`), then a demo scenario with one wired in |
| R11 | What does a periphery node pinned to one uplink lose when that uplink stops, and does a second pinned uplink keep it payable? | The spec says it is unreachable without uplinks or relays; the payer's experience is not specified | `periphery`, extended to two uplinks: stop one core node mid-payment |
| R12 | Does a node with a hostname in a dev network get promoted by two uplinks under dev timings (5 minutes of standing) without the dev core list? | The dev environment names core nodes outright, so promotion may never run there | a custom scenario without `DASSIE_DEV_CORE_NODES` for one node; optional |
| R13 | Can a node outside the dev environment, in the test realm, register with the public testnet's bootstrap nodes and peer? | Needs a public host, certificate and hub funds | a deployed test-realm node; optional |

## Payments, settlement, hubs and STREAM

From [payments.md](payments.md), [settlement.md](settlement.md), [hubs.md](hubs.md),
[ledger.md](ledger.md) and [stream.md](stream.md), at `610efe75`.

| # | Question | Why the spec cannot settle it | Scenario or experiment that answers it |
|---|---|---|---|
| R14 | Does the Open Payments flow (wallet address, incoming grant and payment, quote, interactive outgoing grant, outgoing payment, status reads) run end to end from an Open Payments SDK against a dev node, and where does the payer's approval happen? | The node serves every call; how a client drives the owner's approval outside Open Payments is not specified for a harness | `hub` or `two-nodes`, a client using the SDK; approval through the node's wallet page |
| R15 | Is a client's incoming payment with an expiry over 7 days refused with the error the code writes, and is one created with no expiry given 24 hours? | Values are in code; the HTTP error shape is not stated per case | any scenario: create incoming payments with expiries of 1 day, 7 days and 8 days |
| R16 | Is an unpaid client incoming payment closed for room only at 4,096 open, and deleted 7 days after it closed or expired? | Bounds are in code; seeing them needs a long run or a test clock | node test or a scripted run that fills clients' share; deletion needs time travel or a unit test |
| R17 | What does each settlement over a hub cost: hub operation fees, account and hold reserves, XRP Ledger fees of deposits and withdrawals, and does any of it show in a quote? | The default hub's fee values are in its built-in rules; the quote's content needs a run | `hub`: read the hub rules, then send payments and compare quote, delivered amount and `expenses` accounts |
| R18 | Does a member's hub balance settle near 1,000 largest packets (100 XRP), refilled below 900 and swept above 1,100, and how many XRP Ledger transactions does that take per day of demo traffic? | Thresholds are known; the number of moves depends on traffic | `hub` or the demo network: watch `SubscribeHubEvents` and the owner book's transactions |
| R19 | How fast does a peer get asked to settle and the hold refilled, measured from the Prepare that hits the trigger (1.5 `P`) to the hold growing on the hub? | Depends on block times (blocks only when wanted) and request round trips | `hub`: time a payment that drains a hold |
| R20 | What do a member's books and the payer see when the hub stalls (two of four validators stopped), and does the payout set reach the member's own XRP Ledger account? | Behaviour is specified; the experience and timings are not | `hub`: stop two validators mid-payment; later stop all and submit the payout |
| R21 | How much does a sponsor pay to found a hub (2 XRP default plus fees), and does it come back at shutdown? | The escrow's reserve fate at shutdown is not stated plainly | `hub`: read the sponsor's owner book before and after founding and after a shutdown |
| R22 | Can a payer pay a DSUSD incoming payment from XRP through a member of both hubs, and what does the quote show against spot? | Conversion depends on the converting node's inventory | `two-hubs` |
