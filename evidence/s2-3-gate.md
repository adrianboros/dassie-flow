# S2.3 gate: the Phase 1 notes read against the Phase 2 and 3 run logs

A gate doubts the earlier work. This file reads every run log in `evidence/` (S2.1, S2.2, S3.1,
S3.2 and this session's [`s2-3-sdk-on-dassie.md`](s2-3-sdk-on-dassie.md)) against the notes in
`notes/`, gives each capability the project relies on a status, and says where a log does not show
what a note or an earlier evidence file claims.

**Statuses.** *Seen running*: a run log in this repository shows it. *Source only*: Dassie's spec or
code says it, and no run here shows it. *Contradicted*: a run shows otherwise. A row seen running in
part says which part. Labels inside the text as everywhere: **source** (Dassie `610efe75`),
**inference**, **runtime observation**.

## 1. Capabilities

| # | Capability (as the notes state it) | Status | Run evidence | Source | Gap |
|---|---|---|---|---|---|
| C1 | **Self-owned nodes:** each node has its own key, everything secret derives from its owner's passphrase | **Source only** (identity per key seen) | every run: one fixed node ID per node; every Open Payments answer signed with the node's key, `tag="dassie"` (`s2-3-logs/*.jsonl`) | `spec/overview.md`; `notes/keys-and-custody.md` §1–3 | dev nodes take their keys from Dassie's public vanity table by slot (`s2-2-front-door.md`, `notes/demo-network.md`); no passphrase is used or restored in any run |
| C2 | **Peer-to-peer network:** nodes find each other through bootstrap nodes, peer, and keep bilateral books; no consensus between nodes; 2 advertised peers sought, at most 8 core peerings | **Seen running** (peering, bilateral books); peer counts source only | peer lines with credit and "owes" in every hub run (`s2-2-hub.md`, `s3-1-demo-scenario.md`, `s2-3-logs/status-*.txt`); dashboards draw the peerings | `notes/network.md#how-a-node-finds-peers`; `crates/dassie-peer/src/config.rs` | the networks had 2–10 nodes; neither count was reached or measured |
| C3 | **Core and periphery:** every node starts in the periphery; core by registration and promotion through two edges; a periphery node reaches the network through uplinks and forwards nothing | **Seen running** (periphery, uplinks, dev core); promotion source only | periphery nodes report "reaches the network through its uplinks", uplink "connected", ILP address under the uplink (`s2-1-periphery.md`, `s2-2-market-maker.md`, `s3-1-demo-scenario.md`); the parents' periphery nodes appear in no route but their own payments (`s3-2-gate.md`); d9 took no Prepares (`s3-1-logs/run2-status-after.txt`) | `notes/network.md#core-and-periphery`; `spec/decisions/promotion-to-core.md` | dev scenarios name core nodes outright (`DASSIE_DEV_CORE_NODES`), so registration and promotion never ran; "forwards nothing" is seen as absence in five routes, not tested by a route offered through a periphery node |
| C4 | **Multi-hop routing:** shortest paths, up to 4 first hops, each packet draws its next hop weighted by fees earned | **Seen running** (multi-hop, split over two first hops); fee weighting source only | `two-hubs`: d5 → (d6 and d7) → d8, one payment split over both first hops (`s2-2-two-hubs.md`, routing table and both nodes' books); every S3.2 payment payer → d5 → recipient, joined across nodes by execution condition (`s3-2-gate.md`) | `notes/connector.md#how-a-route-and-a-next-hop-are-chosen` | every fee was 0, so the weighting by fees earned had nothing to weigh |
| C5 | **Fees and spread:** owner-set fee and spread in ppm, charged only between peers, 0 by default; conversion moves from spot by the inventory curve (`k` = 5 %) | **Source only** for fee income; defaults and the curve **seen running** | d5's peer settings `connectorFeePpm: 0`, `fxSpreadPpm: 0`; same-asset packets 100 000 000 in, 100 000 000 out (`s3-2-gate.md`); cross-asset rates about 11–12 % under spot with fee 0 (`s2-2-two-hubs.md`, `s3-2-gate.md`, run 3 in `s2-3-sdk-on-dassie.md`), matching the curve by computation (S3.2, inference) | `notes/connector.md#fees-and-spread-what-is-charged-where`; `crates/dassie-connector/src/charges.rs`, `pricing.rs` | no run set a fee or a spread; no run read the `revenue/fx` or `expenses/fx` accounts, so where the curve's difference is booked is not seen |
| C6 | **Cross-currency payments:** a node holding two assets converts at an inventory-priced rate | **Seen running** | d2 converted in `cross-currency` (`s2-1-cross-currency.md`); d6 and d7 in `two-hubs` (`s2-2-two-hubs.md`); d5 in `kidgarten-demo` (`s3-2-gate.md`, and run 3 of `s2-3-sdk-on-dassie.md` over Open Payments) | `notes/connector.md#how-two-assets-are-converted-and-what-inventory-that-needs` | the failure cases (no funds on the outgoing ledger, T04; no fresh rate, T00) were not run |
| C7 | **Settlement hubs:** peers settle only over hubs, each a ledger kept by 3f+1 validators and backed by an escrow on the XRP Ledger | **Seen running** (peers settle over hubs on the fake ledger); the escrow's guarantees source only | members joined with "100 XRP deposited", "4 of 4 validators answering"; settlement counters ("settlements N delivered … applied … requested") and hub-ledger balances move while owner books do not (`s2-2-hub.md`, `s3-1-demo-scenario.md`, `s2-3-logs/status-*.txt`); d1's two foundings at stage `FOUNDED` (`s3-1-demo-scenario.md`) | `notes/hubs.md#what-the-escrow-guarantees`; `notes/settlement.md#credit-is-the-hold`; `spec/decisions/hubs-only.md` | no run traced a hub operation (`SubscribeHubEvents`), stopped a validator, or ran a hub account to its floor or ceiling; "3 of 4 move escrowed money" and the walk-away bound are not exercised; every hub ran on Dassie's fake XRP Ledger |
| C8 | **Liquidity and market making:** nodes rebalance by swapping with peers; a market maker rebalances between hubs | **Source only** | `market-maker` scenario started and observed only (`s2-2-market-maker.md`); no swap seen in any run | `notes/connector.md#swaps-between-peers`; `spec/areas/rate-feed.md#market-maker` | `dassie market-maker` was not run; the pool was not read; no swap status read |
| C9 | **Front doors and names:** a front door gives periphery nodes `<node ID>.<domain>`; the node signs its answers; the front door reads incoming STREAM secrets; names `<name>.<domain>` built for the test realm | **Seen running** for node-ID addresses; names, signature checking through a front door, and secret visibility source only | `<node ID>.front-door.test` answered 200 through the front door and a full Open Payments payment passed through it in Dassie's own test (`s2-2-front-door.md`); `<node ID>.kidgarten.localhost` 200, `nosuchnode` 404, port in the name 421 (`s3-1-demo-scenario.md`) | `notes/front-doors.md`; `spec/areas/http.md#front-doors` | the dev front door reads no registrars ("no bootstrap nodes: no names are served"), so no `<name>.<domain>` was served; no run verified a node's signature on an answer that came through a front door |
| C10 | **Open Payments served by every node:** wallet addresses, GNAP, incoming and outgoing payments, quotes; the payer's approval is in the owner's wallet, not an Open Payments call | **Seen running** | every operation of a payment from the Elixir SDK against d5, d6 and d7, two payments completed, approval on the wallet's consent page (`s2-3-sdk-on-dassie.md`); the reference client through a front door (`s2-2-front-door.md`). Limits seen: token 1 h, quote 5 min, incoming default 24 h, receive limit alone refused | `notes/payments.md#operations-a-harness-needs-against-what-the-node-serves` | client incoming expiry over 7 days, pending grant 10 min and outgoing deadline 10 min not tried; payers behind a front door not tried with the SDK; four SDK interop findings in `s2-3-sdk-on-dassie.md` |
| C11 | **Packetised payments (STREAM):** a payment travels as many packets of at most 0.1 XRP or $0.10; at most 2.5 largest packets in flight per method each way | **Seen running** (the largest packet); in-flight cap source only | $1.50 sent as 15 packets of 100 000 000 units ($0.10) (`s2-1-two-nodes.md`); full packets of 100 000 000 XRP units at d6 (`s2-2-two-hubs.md`) | `notes/connector.md#the-largest-packet-and-what-it-means-for-a-payment`; `notes/stream.md` | money in flight per peer was not measured; receipts not checked |

No capability is contradicted by a run.

## 2. Where a log does not show what was claimed

1. **"The difference between quote and paid may be the quote's safety margin"** (`s2-1-cross-currency.md`;
   the same gap in `s2-1-two-nodes.md` and `s2-2-hub.md`, "a ceiling"). Left as inference there; now
   **source**: a quote debits the probed rate less STREAM's 1 % slippage, and what the payment does not
   send goes back to the grant (`tests/e2e/third_party_test.ts`, comment on `QUOTED`). **Runtime
   observation** (`s2-3-sdk-on-dassie.md`): quote debit 1.010101011 for 1.000000000 received, sent
   1.000000000. The 12.6 % of `two-hubs` is this 1 % plus the curve, not a fee.
2. **"The default wallet address is the first of the node's wallet-address ledgers in sorted order"**
   (`s3-2-gate.md`). The conclusion holds; "sorted" is the declaration order of the `LedgerId` enum
   (`derive(Ord)`, `crates/dassie-ledger/src/ledger_id.rs`), where every XRP ledger comes before
   every DSUSD one, not alphabetical order (which would put `hub-xrpl-testnet-dsusd+usd` first and
   predict the opposite of what was observed). **Source.**
3. **"The front door's `no names are served` warning is not explained"** (`s3-2-gate.md`). It is
   explained in `s2-2-front-door.md`: the dev front door reads no registrars, so it serves only
   `<node ID>.<domain>` names, never chosen names (**source:** `spec/areas/http.md#front-doors`,
   `apps/dev/src/front_door.ts`). Requests by node ID answering 200 is what that predicts.
4. **"The node names itself by the name it was reached at"** (`s2-2-front-door.md`). True for that
   front-door name, but not in general: a core node reached with Host `d6.localhost` (no port)
   answered with its own `https://d6.localhost:28006/…` URLs (**runtime observation**,
   `s2-3-sdk-on-dassie.md`, operation 2). A node answers with its own configured name for the host.
5. **"Settlement was over the hub … the rest settled"** (`s2-2-hub.md`) and the S3.1 peer lines.
   The counters and hub-ledger balances are runtime observations; "the rest settled" is an
   inference from them, written as observation. No run reads the hub's own operations, so *how*
   settlement over a hub ran is still source only (row C7).
6. **"Transient, while the escrow's ledgers close"** (`s3-1-demo-scenario.md`) for the validators'
   WARN "the hub's escrow is not set up as its rules say: no deposits are credited". Every hub run
   shows it (S2.1, S2.2, S3.1, S3.2, this session) and every run then credited deposits. The WARN's
   literal claim is contradicted by the later state; *why* it appears was never traced in source.
   Still an inference.
7. **Periphery → core payment rejected `T04`** (`s2-1-periphery.md`, stub scheme, left for later).
   Not explained by any later run. Periphery parents paid fine over hubs in S3.1 and S3.2, so it is
   specific to the stub-scheme `periphery` scenario or to that direction; still open.
8. **`delivered undefined`** (S3.1) and the payee "XRP 2.00" for a DSUSD delivery (S2.2): explained
   by S3.2 (receiver on the XRP owner book, converted at spot by the payee). Consistent with this
   session's payments, which named `/pay/dsusd` and were counted in USD.
9. **"Behaviour against the Elixir and Node SDKs is untested"** (`notes/payments.md`). Now tested for
   the Elixir SDK (`s2-3-sdk-on-dassie.md`); the Node SDK only through Dassie's own tests.
10. **Erlang and `.localhost`.** `notes/running-the-dev-network.md` warns that a command-line client
    may not map `.localhost`. **Runtime observation:** OTP 29 on macOS resolved `d6.localhost` to
    127.0.0.1, and trusted the mkcert CA from the system store without options.

## 3. Further statements the demo relies on, against the runs

| Statement | Status after the runs | Evidence |
|---|---|---|
| The owner of a periphery node consents through the front door | the front door shows its own waiting page; the owner approves in the node's wallet on localhost: **seen running** in Dassie's own test | `s2-2-front-door.md` step 3 |
| An honest node is promoted to core | dev scenarios name core nodes; promotion **source only** | C3 |
| Deterministic simulation, one seed replays | **seen running** | `s2-1-simulation.md` (byte-identical trace on replay) |
| Packets in flight bounded; hub account kept at about 1 000 largest packets | 100 deposited per hub and 0.475 kept spendable per peering **seen**; refill and sweep, and the in-flight cap, **source only** | `s2-2-hub.md`, `s2-2-market-maker.md`, C11 |
| Routing weights follow fees earned | **not run** (fees 0) | C4 |
| The quote shows the total cost of a payment | a quote covers the probed rate (hop fees, spread and curve) plus 1 % STREAM slippage; settlement fees are not in it (hub and fake-ledger fees show as the small extra the payer loses, S3.2, inference) | item 1 above; `s3-2-gate.md` |
| A hub's sponsor funds the escrow and the validators sign its genesis | d1 sponsors both hubs, foundings `FOUNDED` **seen**; signatures **source only** | `s3-1-demo-scenario.md` |
| One wallet address per asset; the node is its own authorisation and resource server; the owner consents in their own node | **seen running** | `s3-1-demo-scenario.md` (`/pay/xrp`, `/pay/dsusd`, `/pay/usd` 404); `s2-3-sdk-on-dassie.md` |

## 4. Proposed edits (for the project's summary tables; proposals, not applied here)

**Capabilities.** Add a status column with the values of section 1, and:

- C5: "conversion costs a cross-asset payer about 11–12 % over spot in the dev networks with fee and
  spread 0: the inventory curve plus 1 % STREAM slippage; fee income is untested".
- C9: "names `<name>.<domain>` are built, but the dev front door serves none (it reads no
  registrars); only `<node ID>.<domain>` was seen".
- C10: "seen running from the Elixir SDK 1.0.0, with four interop findings: a wallet address with a
  port is refused by the SDK; Dassie refuses a receive limit alone and the SDK refuses debit and
  receive limits together, so the grant must carry a debit limit alone; the SDK must verify the
  interaction hash with `encoding: :base64url`".

**Overreach corrections.**

- *"A Kidgarten node could forward payments between other participants"*: keep; add "seen in the dev
  network with the node named core outright; the registration and promotion path is untested".
- *"Routing fees create a business model"*: keep "measure, not plan"; add "with fees at 0 the
  cross-asset payer already pays the curve (about 11 % at d5 in the demo network); who books it was
  not read".
- *"Operating a node does not make Kidgarten custodial"*: keep; add "a peer's credit was seen to
  start at 0.475 per peering (4.75 largest packets) and move with holds (0.27–0.85 USD after
  payments)" (runtime observation, `s2-3-logs/status-*.txt`).
- *"Participate as a hub validator"*, *"Market maker"*, *"Communities keep their financial identity"*:
  no run bears on them beyond the dev validators founding the hubs; unchanged.

**Roles.** No run bears on custody. One addition for the integrator: "an Open Payments client must
serve its own wallet address and key set where the node can fetch them over HTTPS; the grant spends
within a debit limit in the payer's asset" (runtime observation, source as above).
