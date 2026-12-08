# Settlement hubs: what a hub is, what its escrow guarantees, and what its sponsor does

A settlement hub is a small ledger kept by n = 3f + 1 validators, backed by one escrow account on
the XRP Ledger, in which members hold balances and fund holds toward their peers. This note covers
founding (the sponsor), the escrow and what it does and does not guarantee, a member's account and
the node's moves between its own XRP Ledger account and the hub, and the test assets.

**Revision.** Every *source* tag is at Dassie commit `610efe75` (the pin in `README.md`); paths are
relative to the Dassie repository. Labels: **source**, **inference**, **untested**. Nothing was run
for this note.

Read with: [settlement.md](settlement.md), [ledger.md](ledger.md), [payments.md](payments.md).

## Roles

| Role | What it does | Source |
|---|---|---|
| Sponsor | picks the validators (only ones it accepts), proposes the terms, fixes the rules and a genesis timestamp, collects the genesis certificate, funds and sets up the escrow account, then joins as a member | `spec/areas/hubs.md#founding-a-hub`, `spec/designs/settlement-hubs.md` §2 |
| Validator | accepts terms (only from sponsors its owner lists), signs one genesis, runs consensus (Simplex) and the hub's ledger, attests deposits and escrow events, co-signs escrow transactions | `spec/areas/hubs.md#the-validator-in-the-node` |
| Member | an account in the hub; funds holds toward peers; redeems and claims from holds toward it | `spec/areas/hubs.md#the-members-side` |

- **Quorum** q = 2f + 1: 3 of 4 validators, 5 of 7. *source:
  `spec/designs/settlement-hubs.md` (glossary)*
- **Testnet default hubs:** an XRP hub and a DSUSD hub, each founded by boot1 with boot1–boot4 as
  validators; a node on the testnet joins the XRP hub by default. Mainnet's default hubs are empty
  placeholders. *source: `spec/areas/hubs.md#in-the-node` (`member::DEFAULT_TESTNET_HUB`,
  `DEFAULT_TESTNET_DSUSD_HUB`)*
- **Validating is opt-in,** per sponsor, through `DASSIE_VALIDATOR_CONFIG`; a node validates a few
  hubs at most. *source: `spec/areas/hubs.md#the-validator-in-the-node`*

## Founding: what the sponsor does and funds

*source: `spec/areas/hubs.md#founding-a-hub`, `spec/decisions/hub-founding.md` (by reference),
`spec/designs/settlement-hubs.md` §2*

1. **Proposes its terms** to each validator it picked; each accepts with a signed acceptance.
2. **Fixes the rules** (terms plus acceptances in its order) and a genesis timestamp, and **asks
   each validator to sign the genesis**. A quorum of *validators'* signatures is the genesis
   certificate; the sponsor hands it to each. The sponsor does not sign it.
3. Once a quorum runs the hub, **funds the escrow** with an owner's payment from its own XRP Ledger
   account (its XRP owner book): by default **2 XRP**, covering the escrow account's and signer
   list's reserves and the fees of setup and of the hub's own transactions; more if the owner says,
   never less than reserves and setup fees. Paid once, even across restarts.
4. **Sets up the escrow:** signer list of the validators' escrow keys (weight 1 each, quorum q),
   `RequireDest`, for a token hub a trust line to the issuer, then disables its master key last.
5. Asks the validators until f + 1 say a quorum checked the escrow (master key disabled, no
   regular key, exact signer list, no other objects).
6. The sponsor then deposits and advertises membership like any member (design §2 steps 6–7).

- **What the sponsor's money is:** the escrow's reserve and fees, not the hub's liquidity. Members'
  deposits are what the escrow holds for them. *source: as above; inference for the contrast*
- **After a testnet reset** the sponsor makes the escrow again at the same address from the same
  derived key. *source: `spec/designs/settlement-hubs.md` (reset paragraph), `spec/areas/hubs.md#the-escrow`*
- **Owner commands:** `dassie hub found`, `dassie hub foundings`. *source:
  `spec/areas/hubs.md#founding-a-hub`*

## What the escrow guarantees

- **Every unit is in exactly one place:** after every block the hub's ledger asserts the escrow
  holds exactly what the hub owes (balances, reserves, holds, pending withdrawals, fees). *source:
  `spec/areas/hubs.md#the-ledger`*
- **Escrowed money moves only with a quorum's signatures** (3 of 4): the master key is disabled
  and the signer list is the validators' escrow keys. *source: `spec/areas/hubs.md#the-escrow`*
- **A deposit counts only once a quorum attested it from proof:** each validator attests only what
  it proved against ledgers the network's UNL validated, never on its server's word; each deposit
  is credited once. Up to f faulty validators can neither invent nor hold back one. *source:
  `spec/areas/hubs.md#what-validators-attest`*
- **A payee is paid from a hold whether the payer cooperates or not:** `redeem` with the payer's
  signed claim, or `claim` with fulfillments before expiry. *source: `spec/areas/hubs.md#holds`*
- **At a stall or shutdown,** each validator signs the payout set of its last final block; any
  member can assemble a quorum's set and submit it, so a member is paid out even if no validator
  stays up. Each account with a disbursal address is paid out to it. *source:
  `spec/areas/hubs.md#payout-bundles`, `#the-escrow`*

## What it does not guarantee

- **More than f faulty validators** (2 of 4 colluding) can fork the hub; a validator that knows of a
  fork signs no payout and leaves funds unpaid. *source: `spec/areas/hubs.md#consensus`*
- **Liveness:** a hub that stalls or shuts down cuts its members off from each other in its asset;
  nothing falls back. The default hubs' validators share a region, so losing one zone that holds
  two of them halts it. *source: `spec/decisions/hubs-only.md`, `spec/areas/hubs.md#in-the-node`*
- **Token issuer:** in a DSUSD hub the issuer can freeze the escrow's line (the hub freezes; only
  claims within a window go) or claw back from it (the hub shuts down; payouts are pro rata to what
  is left). *source: `spec/areas/hubs.md#the-ledger`, `#the-escrow`, `#a-frozen-hub`*
- **Testnet resets** write off every balance, hold and pending withdrawal. *source:
  `spec/areas/hubs.md#what-validators-attest`*
- **Packets in flight and late learning:** a member far from the validators books what it learns of
  too late as its own loss; claim and dispute fees are losses on the peer. *source:
  `spec/decisions/hubs-only.md`, `spec/areas/hubs.md#packets-promises-and-claims`*
- **Not built yet:** gathering signatures under old escrow keys after a key change; publishing
  evidence against faulty validators; closing an account and leaving a hub that has not ended.
  *source: `spec/areas/hubs.md#the-validator-in-the-node`, `#in-the-node`*

## A member's account and the node's moves

- **Joining:** by being paid in by a peer that has an account (`pay`, at least the hub's minimum
  for a new account), or by a deposit to the escrow with tag 0 and the account key in a memo.
  *source: `spec/areas/hubs.md#the-members-side`, `#in-the-node`*
- **What the account trusts:** a statement once f + 1 validators signed it alike; it reads
  operations in log order up to a height a quorum covered. *source:
  `spec/areas/hubs.md#the-members-side`*
- **Near a generous target:** the node keeps its balance, reserves and own holds in the hub near
  **1,000 largest packets** (100 XRP; $100 on DSUSD, *inference* from `P`). Below a floor a tenth
  under, it **deposits from its owner book's XRP Ledger account** back to the target; above a
  ceiling a tenth over, it **withdraws to that account** back to the target. Payments waiting for
  funds raise the deposit. The owner can set the target (at least 10 `P`) or turn the node's own
  moves off. *source: `spec/areas/hubs.md#in-the-node`, `spec/areas/settlement.md#positions-and-thresholds`,
  `spec/decisions/generous-hub-target.md` (by reference)*
- **One move at a time, never paid twice;** a deposit the XRP Ledger applied and the hub never
  credits stays "on its way" until the owner gives it up. *source: `spec/areas/hubs.md#in-the-node`*
- **No move into a hub that is frozen, stalled, shutting down, ended, or made no progress for a few
  minutes.** *source: same*
- **The owner never deposits to the escrow:** the hub ledger reports no deposit address; the owner
  deposits to the node's own XRP Ledger account and the node moves what the hub needs. *source:
  same, `spec/areas/payments.md#where-received-money-is-kept`*

## Fees

- **Hub fees are flat, in the rules, with caps;** accounts and holds lock reserves. A share of each
  fee goes to the hub's reserve account, the rest to the validators whose votes later blocks
  recorded. *source: `spec/decisions/settlement-hubs.md` (by reference), `spec/areas/hubs.md#fees`*
- **XRP Ledger fees:** every deposit and withdrawal between the owner book and the hub; in a token
  hub the escrow's transactions are paid in XRP gas (members top the escrow up to 1 XRP before a
  withdrawal). *source: `spec/areas/hubs.md#the-escrow`, `#in-the-node`*
- **Where they show:** a redeem or claim books only its fee; a hub peering's extra costs are
  `expenses/losses`. *source: `spec/areas/settlement.md#settlement-hubs`,
  `spec/areas/hubs.md#packets-promises-and-claims`*
- **Inference:** these fees belong to settlement, not to one payment: a quote measures the route
  (hop fees, spread, conversion) and does not include them. The default testnet hub's fee values are
  in its built-in rules and were not read for this note: *untested*.

## Test assets and who issues them

| Asset | Ledger | Issuer | How a node gets it | Source |
|---|---|---|---|---|
| Test XRP | XRP Ledger testnet | the network (faucet) | the testnet faucet; the node asks it while its account does not exist, the owner may ask again (one a minute) | `spec/areas/xrpl.md#deposits-and-withdrawals` |
| DSUSD | XRP Ledger testnet, trust line | an account of the Dassie project, run by a keeper program on its own VM | **no faucet**: only by paying XRP through the testnet XRP/DSUSD AMM pool, which the keeper holds at XRP's price from mainnet's XRP/RLUSD pool; the issuer mints only into the pool | `spec/decisions/dsusd.md`, `spec/areas/xrpl.md#dsusd`, `spec/areas/dsusd-keeper.md` |
| Test RLUSD | XRP Ledger testnet | Ripple | **disabled** in Dassie: its pool prices it far from a dollar | `spec/areas/xrpl.md#rlusd`, `spec/decisions/issued-assets.md` |
| Dev dollars / DSUSD on the fake ledger | the node's own fake XRP Ledger, dev and tests only | the fake ledger's issuer, mints on demand | dev scenarios (`dsusd-owner-book`, `two-hubs`, `market-maker`) | `spec/areas/dev.md#scenarios` |
| Stub money | none (a number in a checkpoint) | none | debug builds only; anyone peered can mint it | `spec/areas/settlement.md#the-stub-scheme` |

- **A dollar token is booked as `USD` at par;** its issuer is a counterparty the owner chooses
  (freeze, clawback). The peg guard is off for now. *source: `spec/decisions/issued-assets.md`*
- **Inference:** test funds on the public testnet mean faucet XRP, and DSUSD bought with it; a
  local demo on the dev environment's fake ledger needs neither.
