# Ledger: what an owner book, a peer account and a hub account hold

A Dassie node keeps its own double-entry books. This note says which ledgers it keeps, what the
owner's, a peer's and the settlement accounts hold, and how the books relate to the node's XRP
Ledger account and its hub account.

**Revision.** Every *source* tag is at Dassie commit `610efe75` (the pin in `README.md`); paths are
relative to the Dassie repository. Labels: **source**, **inference**, **untested**. Nothing was run
for this note.

Read with: [settlement.md](settlement.md), [hubs.md](hubs.md), [payments.md](payments.md).

## Ledgers

- **A ledger is `<settlement family>+<currency>`,** from a closed list; one ledger per scheme. On
  the testnet: `xrpl-testnet-xrp+xrp`, `xrpl-testnet-dsusd+usd` (owner books), and the hub ledgers
  of `hub-xrpl-testnet-xrp` and `hub-xrpl-testnet-dsusd`. Live-realm ledgers are refused but by a
  dev switch. *source: `spec/areas/ledger.md#ledgers-and-amounts`,
  `spec/areas/hubs.md#in-the-node`*
- **Two tokens of one currency are two ledgers,** each issuer a counterparty. *source: same,
  `spec/decisions/issued-assets.md`*
- **Every amount is an unsigned integer at scale 9;** ILP amounts apply without conversion. *source:
  `spec/areas/ledger.md#ledgers-and-amounts`*

## Three kinds of holding

| Holding | Where it is | What the books keep | Source |
|---|---|---|---|
| **Owner book** | the node's own XRP Ledger account (XRP, or a token on a trust line) | a scheme that never peers: the owner's deposits and withdrawals, ledger fees and reserve, gas, and the owner's payments into a hub | `spec/areas/settlement.md#owner-books`, `spec/areas/xrpl.md#owner-books` |
| **Hub account** | the node's account in a settlement hub, an external asset named by the hub scheme (`hub-xrpl-testnet-xrp`) | balance, reserves and the node's holds toward its peers; peers' holds toward it are theirs until taken | `spec/areas/hubs.md#the-members-side`, `#in-the-node` |
| **Peer account** | on the hub's ledger, per peer and method | `assets/interledger/<peer>` (debt both ways) and `contra/trust/<peer>` (credit extended = own hold toward the peer) | `spec/areas/ledger.md#chart-of-accounts`, `spec/areas/settlement.md#credit` |

- **`assets/settlement`** stands for the holding the ledger's scheme settles in, kept in step with
  it; **the external ledger is authoritative** for what it holds, and the owner sees each holding as
  the ledger last said. *source: `spec/areas/ledger.md#chart-of-accounts`,
  `spec/areas/settlement.md#external-assets`*
- **The owner's group** per ledger: `equity/owner` and every owner account under it (payer, BTP
  tokens, swap endpoint, `equity/suspense`, `revenue/fees`, `revenue/fx`, `expenses/fx`,
  `expenses/losses`), limited as one total: the owner cannot spend money the node does not have.
  *source: `spec/areas/ledger.md#limits-and-groups`, `#the-owners-accounts`*
- **Receivers credit `equity/owner`;** the payer debits `equity/owner/local/pay`. *source:
  `spec/areas/payments.md#receiving`, `#outgoing-payments`*
- **One balance per asset to the owner:** received money arrives in the hub; the hub keeps a float
  near its target and sweeps the rest to the owner book; the owner's Send pays from the hub.
  *source: `spec/areas/payments.md#where-received-money-is-kept`, `#the-owners-send`*

## What the ledger refuses and records

- **Packets and settlements are refused** when they would break a limit; **reports** (deposits,
  withdrawals, reconciliations, ledger fees, losses) are recorded even below zero, and spending is
  then refused until the group recovers. *source:
  `spec/areas/ledger.md#what-the-ledger-refuses-and-what-it-records`*
- **Fulfills are booked as final,** each node its own. *source:
  `spec/areas/ledger.md#fulfills-booked-as-final`*
- **Every step is journaled** in one SQLite transaction before the node acts on it; pending packet
  transfers are not journaled (they cannot survive a restart). *source:
  `spec/areas/ledger.md#the-journal`*
- **Balance changes found at a restart** go through `equity/suspense` as a reconciliation; leaving
  a hub that ended writes off its holding through suspense. *source:
  `spec/areas/settlement.md#checkpoints-and-activation`, `spec/areas/hubs.md#leaving-a-hub-that-ended`*

## What a reader of the books should expect

- **Inference:** a payment received shows on the hub's ledger, not the owner book; the owner
  book changes only by the node's moves (deposit, withdrawal) and their XRP Ledger fees, each side
  booked when it sees it.
- **Inference:** a hub deposit on its way shows as a withdrawal on the owner book before it shows as
  a deposit on the hub ledger; a reconciliation must allow for that gap.
- **Untested:** the exact accounts a payment, a settlement and a hub move touch, in a run's journal.
