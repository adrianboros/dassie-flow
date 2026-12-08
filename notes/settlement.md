# Settlement: when and how peers settle

What a node lets a peer owe it, when it asks a peer to settle, how much it pays when asked, and
how settlement messages reach the books exactly once. Peers settle only over settlement hubs; the
hub itself is in [hubs.md](hubs.md).

**Revision.** Every *source* tag is at Dassie commit `610efe75` (the pin in `README.md`); paths are
relative to the Dassie repository. Labels: **source**, **inference**, **untested**. Nothing was run
for this note.

Read with: [hubs.md](hubs.md), [ledger.md](ledger.md), [connector.md](connector.md) (the largest
packet and money in flight), [network.md](network.md) (withdrawal and ending a peering).

## Peers settle only over hubs

- **No direct settlement.** Every XRP Ledger scheme is an *owner book*: it holds the owner's funds
  on that ledger, pays into a hub and takes what a hub pays out, and peers with nobody. A pair that
  shares no hub does not peer (apart from the test stub with unlimited trust). *source:
  `spec/decisions/hubs-only.md`, `spec/areas/settlement.md#owner-books`*
- **One hub per asset per node;** several assets, several hubs. Every hub two nodes share is a
  settlement method of their peering, each method settled on its own. *source:
  `spec/decisions/hubs-only.md`, `spec/areas/settlement.md#positions-and-thresholds`*
- **When a hub fails,** its method is unavailable on every peering over it; nothing falls back. A
  peering left with no method ends. *source: `spec/decisions/hubs-only.md`*
- **Accepted cost:** liveness for safety; a node pays account reserve, hub fees and XRP Ledger fees
  to be in a hub; every peering trusts the hub's validators. *source: same, "Accepted"*

## Credit is the hold

- **Over a hub, the credit a node extends to a peer is its own hold toward the peer** (its money
  set aside in the hub, from which the peer is paid whether the node cooperates or not) plus its
  settlements to the peer still on their way. It starts at nothing. Nothing is extended beyond it.
  *source: `spec/areas/settlement.md#credit`*
- **What a peer can cost a node:** at most the credit it extends plus what is in flight (at most
  2.5 largest packets per method each way, [connector.md](connector.md)), plus the losses a hub
  peering books (claim fees, packets paid late). *source: `spec/areas/settlement.md` (intro),
  `spec/areas/hubs.md#packets-promises-and-claims`*
- **The credit is never announced** to the peer. *source: `spec/areas/settlement.md#credit`*
- **While a hub account is short,** each peer gets an allotment: at least a largest packet, core
  peers before downlinks, then by fees earned. *source: same,
  `spec/decisions/hold-allotment.md`*

## When a node asks, and how much it pays

The creditor asks; the debtor decides how much. *source:
`spec/areas/settlement.md#positions-and-thresholds`, `crates/dassie-settlement/src/policy.rs`*

```
position = what the peer may still owe us (credit extended + what we owe it, net of our settlements in flight)
ask the peer to settle   when position ≤ trigger
when asked, settle       (position − trigger) / 2, or nothing if below the least settlement
```

Thresholds in largest packets `P` of the method's ledger (`P` = 0.1 XRP or $0.10, see
[connector.md](connector.md)): *source: `spec/areas/settlement.md#positions-and-thresholds`*

| Threshold | In `P` | For XRP | For a dollar ledger |
|---|---|---|---|
| Trigger to ask | 1.5 | 0.15 XRP | $0.15 |
| Least settlement | 1 | 0.1 XRP | $0.10 |
| Money in flight with a peer, each way | 2.5 | 0.25 XRP | $0.25 |
| Least default credit | 7.5 | 0.75 XRP | $0.75 |
| Kept spendable in the hub per peering | 4.75 (at most 50 in all) | 0.475 XRP | $0.475 |
| Hub target (own holds included) | 1,000, moved a tenth either way | 100 XRP | $100 |

The XRP and dollar columns are *inference* (thresholds × `P`).

- **Asked as soon as** a Prepare from the peer leaves it at the trigger, and at every settlement
  check as backstop; at most once a minute per method otherwise; one request per method in flight.
  *source: `spec/areas/settlement.md#asking-a-peer-to-settle`*
- **A payee over a hub also asks** once the payer's hold toward it has room for no more than its
  trigger. *source: `spec/areas/hubs.md#in-the-node` ("Asking to settle")*
- **A node settles only to answer a request,** never on its own, not even at a peering's end. One
  settlement per method at a time. A request it cannot fund now is kept and funded as soon as it
  can. *source: `spec/areas/settlement.md#settling-on-request`*
- **Over a hub, settling is funding the payer's hold toward the payee.** The `settlement` message is
  a bare notice; the payee books what the hub says arrived. *source:
  `spec/areas/settlement.md#settlement-hubs`*
- **Nothing is settled for a peering's end.** *source:
  `spec/areas/settlement.md#settling-at-a-peerings-end`*
- **No peer is asked while its settlement cannot reach us** (hub shutting down, stalled, ended);
  a method that cannot receive for as long as a silent peer is kept is dropped. *source:
  `spec/areas/settlement.md#when-peers-cannot-pay-us`*

## Exactly once

- **Outgoing:** check → prepare → book a durable pending transfer → execute → post on finalize or
  void on cancel; a restart hands pending ones back to the scheme. *source:
  `spec/areas/settlement.md#outgoing-settlements`*
- **Channels:** one per pair of nodes, outliving the peering; each message carries a sequence that
  never resets; applied once, acknowledged again as a copy. Idle channels close to disk. *source:
  `spec/areas/settlement.md#settlement-channels`*
- **Accounts are budgeted:** core peers' and downlinks' accounts each take half the room the node's
  own accounts leave, counted by the kind they were opened as, so downlinks cannot fill the room
  core peerings need. *source: `spec/decisions/account-budgets.md`*

## The test stub

- **With unlimited trust** (default for tests not about settlement, and the dev scenarios
  `two-nodes`, `six-nodes`, `one-node`, `periphery`): never settles, never runs out of room. **With
  commitments:** emulates a hub member's holds without a hub. Only debug builds run it. *source:
  `spec/areas/settlement.md#the-stub-scheme`, `spec/areas/dev.md#scenarios`*
- **Inference:** a dev scenario on the stub says nothing about settlement; settlement shows only
  in `hub`, `two-hubs`, `cross-currency`, `market-maker` and `live-hub`.
