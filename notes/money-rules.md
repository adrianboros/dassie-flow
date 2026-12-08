# Money rules: what the orchestrator must keep true

Written before any orchestrator code exists, so that the code is held to rules it did not
choose. This note has three parts: the objects and their state machines, the rules of
reconciliation, and the invariants as properties a test can check, each with a planted fault that
must make its test fail.

**Labels.** Every statement here is one of: *source* (Dassie code or spec, at the pinned revision
in `README.md`, by path), *inference*, *runtime observation* (with its evidence file), or
*decision*. A decision is a rule this project chooses; it is not a fact about Dassie. Three
decisions were taken by the project owner before this note and are marked *owner decision*; more
were taken on 8 Dec 2026, after the domain was first built against this note, and are marked
*owner decision, 8 Dec*; the rest are design decisions made here and open to challenge. Where a
decision rests on a source fact, the fact is cited next to it. The 8 Dec decisions are gathered in
§8 with what each changed.

**Scope.** The orchestrator is a small test-money application: it records who owes what to whom,
creates payment requests against Dassie nodes over Open Payments, and reconciles from what the
receiving side reports. It never holds money. Nothing here is a product rule for any real
organisation; the organiser, families, collectors and schools are synthetic.

## 1. Objects

| Object | What it is | Decision or source |
|---|---|---|
| **Collection** | One purpose, one collector, one asset, a set of obligations. For example a school trip or a fundraiser. | decision |
| **Collector** | A *role* the organiser assigns when opening a collection: a school, a teacher or a parent. Each possible collector has a receiving wallet of their own; the collection's receiving wallet is the collector's. | owner decision (the three kinds must each work) |
| **Obligation** | What one family owes in one collection: a set of **lines**, a **schedule** of scheduled amounts with due dates, a running record of what has been applied. One obligation per family per collection. | decision |
| **Line** | One priced item on an obligation (a seat, a discounted second seat, a donation pledge). A line may carry an opaque reference to a participant; payment records never need the participant's identity. | decision |
| **Scheduled amount** | One instalment: an amount and a due date. A full-payment obligation has exactly one. | decision |
| **Attempt** | One try at paying some of an obligation: one incoming payment created at the collector's wallet, handed to a payer, watched until it ends. | decision |
| **Receipt** | What the receiving side reports for one incoming payment: its identity and the cumulative amount it has received. The only thing that ever credits an obligation. | decision, resting on the source facts in §4 |
| **Leg** | In a split collection, one of several receiving sides. A leg has its own collector wallet, its own share of each obligation and its own attempts. | decision |
| **Payer** | A wallet that pays an attempt. For a family, any of its guardians. The orchestrator never needs to know which guardian paid, only which wallet, and only for diagnostics. | decision |

**Money.** Every amount in a collection is an integer count of the smallest unit of the
collection's asset, the asset of the collector's receiving wallet address (*decision*). A receipt
is counted in the asset the incoming payment reports, which is the asset of the wallet address it
was created on (*source:* `spec/areas/payments.md#wallet-addresses`: an incoming payment lives on
the ledger of one wallet address). What a payer sends in another asset is converted on the way
and is of no concern to the rules here; only what arrives at the collector counts (*inference*,
consistent with the cross-asset runs recorded in `evidence/s3-2-gate.md`). An observation that
reports an amount in another asset code or scale than the collection's is not counted anywhere: it
is logged for the operator and changes nothing (*decision*, following from the rule that every
amount of a collection is in its asset).
A split's legs share one asset, the collection's: a split whose legs' collector wallets differ in
asset or scale is refused when it opens (*owner decision, 8 Dec*).

**Nothing stored that can be derived.** Totals, balances, "paid" flags and progress are computed
from lines, waivers and receipts every time they are shown. Nothing caches a total (*decision*;
the point of every property in §6).

## 2. The collection

### Settings fixed when the collection opens

- The **collector** (school, teacher or parent) and so the receiving wallet address. Fixed once
  open: a change means closing this collection and opening another; receipts stay with the
  wallet that received them (*decision*).
- The **asset**: that of the receiving wallet address (*decision*).
- The **schedule options** a family may choose from: full payment, and when time allows,
  instalment schedules. Each option is a list of (fraction, due date) pairs that sum to the whole
  (*decision*).
- **Starts with a payment at signup**: a per-collection setting. When set, every instalment
  schedule's first scheduled amount falls due the day the family accepts the obligation; when not
  set, the first falls due on the first scheduled date (*owner decision* that it is a per-collection
  choice; the two meanings are a *decision* here).
- The **due date** of the collection: the latest due date of any schedule (*decision*).
- For a **fundraiser**, a **target** amount (*decision*; §5).
- For a **split**, the **legs**: each with its own collector and wallet, and a rule giving each
  obligation's share per leg, either a fixed amount per line or a percentage of the line
  (*decision*; §5).

### Collection states

```
draft ──open──▶ open ──close──▶ closed
```

| From | To | Trigger | What changes |
|---|---|---|---|
| draft | open | organiser opens it; the collector is resolved and its wallet address answers | obligations can be issued; settings above become immutable |
| open | closed | organiser closes it | no new attempt may be created on any of its obligations, and no obligation may be issued on it (*owner decision, 8 Dec*); everything else continues |

- **A due date blocks nothing.** Passing the collection's or an obligation's due date changes
  what is shown (overdue), never what is allowed (*owner decision*).
- **Only closing stops new attempts.** After close, attempts already underway are still
  reconciled, and any receipt that is confirmed after close is still recorded and applied
  (*owner decision* for the stop; *decision* for the continued reconciliation, resting on the source
  fact that the node goes on reporting an incoming payment's received amount after the
  orchestrator's own state changes, *source:* `notes/payments.md#the-life-of-an-incoming-payment`).
- There is no reopen. A closed collection that should continue is replaced by a new one
  (*decision*).

## 3. The obligation

### Amounts

For an obligation *O*:

- **owed(O)** = sum of its lines' amounts − sum of its waivers (+ dated adjustments, P17). A waiver
  is a dated reduction the organiser records; it is not a receipt (*decision*). owed(O, L) is never
  negative: a waiver or adjustment that would take it below zero is refused (*owner decision,
  8 Dec*).
- **received(O)** = sum of the cumulative received amounts of its distinct receipts (§4).
- **applied(O)** = min(received(O), owed(O)), applied to scheduled amounts oldest due date first.
- **excess(O)** = received(O) − applied(O), zero or more. Excess is flagged to the collector; any
  refund is a separate outgoing payment, outside these rules.
- **outstanding(O)** = owed(O) − applied(O).
- **due now(O)** = the sum of scheduled amounts due **on or before** today, minus applied(O), not
  below zero. An amount is due on its due date (*owner decision, 8 Dec*). "Today" is the calendar
  date in UTC, for every collection (*owner decision, 8 Dec*).
- **The schedule after a waiver.** What a waiver or a downward adjustment takes off owed(O) comes
  off the **latest** scheduled amounts first, so the schedule still sums to owed(O) and what is
  already due stays due (*owner decision, 8 Dec*). What an upward adjustment adds goes on the
  **latest** scheduled amount, the mirror of a waiver (*owner decision, 8 Dec*). Upward
  adjustments are added before reductions are taken off, so the schedule does not depend on the
  order the records were made in, and it always sums to owed(O) since owed is never negative
  (*inference*).

### Obligation states

```
draft ──issue──▶ open ──(outstanding = 0)──▶ paid
  │                │
  │                └──cancel──▶ cancelled
  └──discard──▶ (gone)
```

| From | To | Trigger | Notes |
|---|---|---|---|
| draft | open | the organiser **issues** it (or the family accepts an offered schedule) | lines and schedule become immutable, except by waiver; the payer is notified. Draft is the state in which lines can still change (*decision*). An obligation with nothing owed (owed(O) = 0) is not issued: issuing it is refused (*owner decision, 8 Dec*) |
| draft | gone | organiser discards it | nothing was owed, nothing was received |
| open | paid | a receipt is applied and outstanding(O) becomes 0 | computed, never set by hand. A later waiver that brings outstanding to 0 also makes it paid, including a waiver that brings owed(O) to exactly zero: an obligation waived to zero is settled (*owner decision, 8 Dec*) |
| open | cancelled | organiser cancels participation | scheduled amounts due after the cancellation date never fall due. Receipts already applied stay applied; the organiser's decision on what to retain or refund is recorded as a waiver and, if money goes back, a separate outgoing payment. Cancelling is allowed while an attempt is active: the attempt runs to its end and any receipt applies (*owner decision, 8 Dec*). A cancelled obligation still accepts attempts for what was already due (§4; *owner decision, 8 Dec*); in a split, each leg does so independently (§5; *owner decision, 8 Dec*) |
| paid | open | a waiver is withdrawn, or a line is corrected by the organiser with a dated adjustment | rare; the state follows the numbers, so it is allowed |

**Overdue** is not a state. It is a flag: `open` and due now(O) > 0. It affects reminders and
display only (*owner decision*).

**One obligation per family.** The family is the member; the guardians are payers. Any guardian
sees the same outstanding amount and may start an attempt, subject to §4's one-active-attempt rule
(*decision*).

**Reminders.** The organiser may send or resend a reminder to an obligation that is `open`,
overdue, has no active attempt, and whose collection is `open`. Eligibility is rechecked at the
moment of sending, after a reconciliation read (*decision*; reminders move no money, but a reminder
sent to a family whose payment is pending would be a visible wrong answer).

## 4. The attempt and reconciliation

### Why reconciliation reads the receiving side

- **Source:** an incoming payment's `receivedAmount` is the node's own count of what arrived on
  its ledger for that payment; it may exceed `incomingAmount` only by a packet tolerance; the
  payment completes when received reaches its amount, never short
  (`spec/areas/payments.md#receiving`; `notes/payments.md#the-life-of-an-incoming-payment`).
- **Source:** past its expiry an incoming payment accepts no more packets, and reading it says it
  has expired (`crates/dassie-node/src/engine/core/incoming.rs`, lines 273 and 604).
- **Source:** an incoming payment that received nothing is deleted seven days after it completed,
  closed or expired; one that received anything is kept (`crates/dassie-node/src/store/payments.rs`,
  `UNPAID_RETENTION_MS`).
- **Inference:** the outgoing side's status is a diagnostic. A sender can lose the final fulfil
  and believe it failed while the receiver was paid; the receiving side's count is the only fact
  about what the collector has. So nothing on the paying side ever credits an obligation.

### Attempt states

```
created ──▶ open ──▶ receiving ──▶ complete
               │          │
               │          ├──▶ expired
               └──────────┴──▶ failed
created ──▶ failed
```

| State | Meaning | Active? |
|---|---|---|
| `created` | the orchestrator has recorded the attempt and is about to create the incoming payment | yes |
| `open` | the incoming payment exists at the collector's wallet; nothing received yet; the payer may be quoting, approving, or have walked away | yes |
| `receiving` | the incoming payment reports a received amount greater than zero and less than requested | yes |
| `complete` | the incoming payment reports completed, or received ≥ requested, whatever status the same report gives | no |
| `expired` | the incoming payment reports expired, or the orchestrator's read finds it gone (deleted unpaid) | no |
| `failed` | creating the incoming payment failed, or the payer's side reported a definite failure before anything was received and the orchestrator chose to end the attempt | no |

| From | To | Trigger |
|---|---|---|
| created | open | the incoming payment is created and its identity (its URL) is stored on the attempt |
| created | failed | creation refused (for example the node's client share is full, HTTP 429; *source:* `notes/payments.md`, `make_room`) |
| created | failed | the outcome of the creation call is unknown and a list of the collector's incoming payments taken after the requested expiry has passed by the node's clock, and less than seven days after it, shows no request carrying this attempt's identifier. Before that moment the attempt stays `created` (*decision*, owner, 8 Dec; the seven-day bound kept as written on review, *owner decision, 8 Dec*; *inference* that such a request would still be listed, see `notes/adapter-contract.md` §11, G1). "The node's clock" is the time the list result itself carries from the provider (`providerTime`, contract §5.3); a list result without it resolves nothing, and the attempt stays `created` (*decision*) |
| open | receiving | a reconciliation read shows 0 < received < requested |
| open, receiving | complete | a read shows completed, or received ≥ requested |
| open, receiving | expired | a read shows expired, or the incoming payment is not found |
| open | failed | the orchestrator ends it on a definite payer-side failure with nothing received; a `receiving` attempt is never failed, it waits for completion or expiry |

**Terminal states** are `complete`, `expired`, `failed`. A terminal attempt never leaves its state.
Its receipt, if any, can still change (below).

**Received the amount, reported as something else.** An adapter that follows the contract never
reports `expired` or `receiving` for a request whose received amount has reached its amount: it
reports `completed` (contract §4, rule 2). If an observation does, received ≥ requested still makes
an active attempt `complete`; a terminal attempt does not move, and its receipt is set as always
(*decision*).

**Closed early.** An incoming payment closed before its expiry, with nothing or only part received, reports completed and so makes the attempt `complete`. The attempt is not mapped to `expired`; the obligation stays open for what is still outstanding, and the receipt is what arrived (*decision*, owner, 8 Dec).

**The requested amount** of an attempt is outstanding(O) at the moment of creation, for a
full-payment obligation, or due now(O) if the organiser or payer chooses to pay only what is due
(*decision*). Never more than outstanding(O). No other amount may be chosen. Paying only what is
due now is offered outside splits only: an attempt on a leg always asks for the leg's outstanding
(*owner decision, 8 Dec*). On a cancelled obligation an attempt asks for due now(O), whichever is
chosen, since nothing after the cancellation falls due (*owner decision, 8 Dec*). On a leg of a
cancelled split it asks for due now(O, L), the leg's own, computed independently of the other
legs (*owner decision, 8 Dec*; how due now(O, L) is computed is in §5). The attempt also records
the expiry it asked for;
the node's own maximum for a client is seven days and its default 24 hours (*source:*
`notes/payments.md`, `IncomingPolicy::DEFAULT`).

### One active attempt per obligation (per leg)

At any moment at most one attempt of an obligation (of a leg, in a split) is in an active state.
Creating a second is refused while one is active; the refusal shows the active attempt's payment
request, so a second guardian can pay the same request instead of racing it (*decision*). The check
and the creation are one atomic step in the orchestrator's store, not a read followed by a write
(*decision*; the property P4 plants exactly that race).

**Expiry on the orchestrator's clock is provisional.** The orchestrator may *show* an attempt as
likely expired once its requested expiry has passed, but the attempt leaves `open`/`receiving`
only on what the node reports (*decision*). Reason: the node's clock decides which packets it
accepts; a local clock running ahead would refuse a new attempt's creation for an obligation
whose old attempt the node still serves, or create a competing request. Clock skew between the
orchestrator and a node is an *inference* about deployments, not a Dassie fact.

### Receipts: identity, once-only application, partial, late, excess

- **Identity.** A receipt is identified by the incoming payment's URL, which includes the wallet
  address it lives on (*source:* Open Payments resource URLs, `notes/payments.md#what-a-node-serves`).
  There is exactly one receipt record per incoming payment URL. It is created on the first read
  that shows received > 0 and **updated**, never duplicated, on every later read (*decision*).
- **A receipt's amount is a level, not an increment.** `receivedAmount` is cumulative
  (*source:* `spec/areas/payments.md#receiving`). Reconciliation *sets* the receipt's amount to the
  value read; it never adds the value read to a running sum. Reading the same payment twice, or
  reading it from two processes at once, therefore changes nothing (F4).
- **Received amounts never go down.** A read reporting less than the stored receipt is logged as
  an anomaly and ignored (*decision*; *inference:* it would mean a different node or a reset
  state directory, both of which the operator must look at).
- **Partial payment (F3).** When received < requested, the attempt is `receiving`; the receipt is
  applied to the oldest scheduled amount with something unpaid; outstanding(O) falls by what was
  received; nothing is marked paid. If the attempt then expires, the partial receipt stays applied
  and a new attempt may be created for the remainder, that is for outstanding(O), not for the old
  requested amount (*decision*).
- **A payment that arrives after its attempt expired.** On Dassie a packet cannot be accepted
  after expiry (*source* above), so money cannot arrive at an expired incoming payment. What can
  happen is that the *orchestrator learns* of a receipt after it recorded the attempt as expired:
  a read that raced with the last packets, a read made after a gap, or a local clock ahead of the
  node's. Rule: a receipt found on any incoming payment the orchestrator created is applied to its
  obligation whatever the attempt's state; the attempt's state does not change (expired is
  terminal) and the event is logged as a late receipt (*decision*). An obligation can therefore be
  `paid` with no `complete` attempt. If a replacement attempt was already created for the
  remainder, both receipts apply; whatever exceeds owed(O) becomes excess, flagged to the
  collector.
- **Receipts the orchestrator did not ask for.** Reconciliation lists all incoming payments on the
  collector's wallet address it can see. One it did not create (no attempt holds its URL) is
  recorded as an *unmatched receipt* on the collection, counted in the collection's received
  total and in fundraiser progress, applied to no obligation until the organiser matches it to one
  by hand (*decision*). Matching is an applied, dated act, reversible, and is the only way a receipt
  moves between obligations.
- **A wallet shared by several collections.** A collector wallet address may serve several
  collections (open or closed) at once. An unmatched receipt on such a wallet is **held on the
  wallet**: it is in no collection's totals until the organiser assigns it to one of them, a dated,
  reversible act like matching; after that it is an unmatched receipt of that collection (*owner
  decision, 8 Dec*). Conservation (P19) then holds per wallet: what the collections on it received,
  plus what is held on it.
- **Excess.** applied(O) is capped at owed(O); the rest is excess(O) and is shown to the collector.
  The orchestrator never requests more than outstanding(O), so excess arises only from a late
  receipt beside a replacement, from the packet tolerance (*source:* received may exceed the
  amount by a tolerance of less than a thousandth), or from a payer sending to a request twice.
- **Wallet of record.** A receipt counts for a collection only if its incoming payment lives on
  that collection's collector wallet address (of that leg, in a split). The same amount arriving
  at another address of the same node is not a receipt of this collection (*decision*; *source* for
  the premise that a node may serve several wallet addresses and that each incoming payment lives
  on one: `notes/payments.md#wallet-addresses`).

## 5. Splits and fundraisers

### A split is independent legs

A split collection sends each family's obligation to two or more receiving sides, for example
the school for the trip and a parents' association for the gift. The rule: **the split is
orchestration, not a transaction.** Each leg has its own collector wallet, its own share of each
obligation, its own attempts, its own receipts, its own reconciliation (*decision*). Nothing
across legs is atomic: a family can have paid the school and not the association, and the
display says so per leg. There is no "all legs or none" and no compensation: if one leg's attempt
fails, the others are untouched.

Per obligation, each leg *L* has owed(O, L), applied(O, L), outstanding(O, L) computed exactly as
in §3 from the leg's share of each line and the leg's receipts. An obligation whose line does not
name a share for every leg, or whose shares do not sum to the line's amount, cannot be issued
(*decision*). The obligation is `paid` when
every leg's outstanding is zero. A waiver names a leg. An attempt belongs to one leg; the
one-active-attempt rule holds per (obligation, leg).

The shares of a line across legs sum to the line's amount (*decision*; property P11 checks it).
All legs are in the collection's asset (§1; *owner decision, 8 Dec*).

**A cancelled split.** Each leg accepts attempts for what is already due on it, independently, as
an ordinary cancelled obligation does (*owner decision, 8 Dec*). A leg has no stored schedule; its
schedule is the obligation's schedule option applied to the leg's share of the lines, built by the
same rule as the obligation's own (the last part taking the rounding remainder), with the leg's
waivers and adjustments taken off or added as in §3. due now(O, L) is that schedule's amounts due
on or before today and on or before the cancellation, minus applied(O, L), not below zero
(*inference* from the decision; the leg schedules of one obligation may round differently from
its own schedule by a few smallest units per date). An attempt on a leg asks for the leg's
outstanding while the obligation is open (Q7); this is used only once it is cancelled.

### A fundraiser target is progress, not escrow

A fundraiser collection has a target. **progress** = the sum of received amounts over all its
obligations plus its unmatched receipts, in the collection's asset: every distinct receipt counts,
money beyond a pledge or beyond the target included, and nothing is capped (*owner decision,
8 Dec*). Money beyond a pledge is still that obligation's excess (§3, P7). Pledges (lines on open
obligations) are not progress; a pledge is not a guaranteed charge. Reaching the target changes
what is shown and nothing else: it closes nothing and blocks nothing; receipts after the target
count further (*decision*). There is no escrow: money that arrived is the collector's whether or
not the target is reached; what the collector does if it is not reached is outside these rules.

## 6. Properties, each with a planted fault

Each property is written so a test can generate cases (sequences of lines, waivers, attempts,
reads of received amounts, closes, clock moves) and check it on every step. The planted fault is a
one-line mutation of the implementation that must make the property's test fail; a test that
survives its planted fault is not testing the property. The faults are chosen to be the
plausible bug, not an absurd one.

| # | Property (holds after every step) | Planted fault that must fail it |
|---|---|---|
| **P1** | received(O) = sum over the distinct incoming-payment URLs of O's receipts of the latest amount read for each. Reading the same payment any number of times, in any order, with the same values, leaves received(O) unchanged. (F4) | On each read, add the value read to the receipt's stored amount instead of replacing it. |
| **P2** | Reconciliation is idempotent and order-insensitive: for any set of reads *R*, applying *R* once, twice, or from two concurrent workers gives the same receipts and the same totals. (F4) | Record a receipt keyed by (URL, read timestamp) instead of URL alone. |
| **P3** | After a read with 0 < received < requested: applied(O) increased by exactly the received amount (capped by owed), outstanding(O) = owed(O) − applied(O) > 0, O is not `paid`, the attempt is `receiving`. A later read with the same amount changes nothing. (F3) | Mark the obligation `paid` on any read with received > 0. *Or:* compute outstanding as owed − requested instead of owed − applied. |
| **P4** | At most one attempt per (obligation, leg) is in {created, open, receiving}. Holds under concurrency: *N* guardians creating at once yields exactly one new attempt and *N − 1* refusals that name it. | Check for an active attempt and then insert in two separate store operations. |
| **P5** | For every attempt in `expired`: it never leaves `expired`; a new attempt for the same (obligation, leg) can be created while the collection is open; every incoming payment the orchestrator created is referenced by exactly one attempt (nothing orphaned). (F1) | On expiry, delete the attempt row instead of marking it, so the incoming-payment URL is no longer referenced. *Or:* create the incoming payment before the attempt row exists. |
| **P6** | A read showing received > 0 for an incoming payment whose attempt is terminal still creates or updates its receipt and applies it; the attempt's state does not change. | Skip reconciliation reads for attempts in a terminal state. |
| **P7** | applied(O) ≤ owed(O); applied(O) + excess(O) = received(O); excess(O) ≥ 0; if excess(O) > 0 it is listed in the collector's excess report. | Apply received amounts without the cap, so applied can exceed owed and outstanding can go negative. |
| **P8** | An obligation whose due date has passed accepts a new attempt exactly as one that has not; after `close`, creating an attempt is refused but a read with a higher received amount still updates the receipt and totals. A scheduled amount is due on its due date. A cancelled obligation accepts an attempt for exactly what fell due on or before its cancellation, less what was applied; on a leg of a cancelled split, exactly what fell due on that leg, less the leg's applied (*owner decisions, 8 Dec*). "Today" is the UTC date (*owner decision, 8 Dec*). | Refuse attempt creation when due now(O) > 0. *Or:* stop the reconciliation loop for closed collections. *And, for the split part:* take a leg's due amount from the whole obligation's schedule. |
| **P9** | A receipt counts for collection *C* only if its incoming payment's URL is on *C*'s collector wallet address (of the leg). Given two collections with different collectors and equal amounts, a receipt at one never changes the other's totals. Switching the collector of a draft collection to each of school, teacher and parent yields a collection whose receipts are those at that wallet. | Match receipts to attempts by (amount, time window) instead of by URL. |
| **P10** | For an instalment schedule of *n* amounts: the scheduled amounts sum to owed(O); when the collection's *starts with a payment at signup* setting is on, the first due date equals the acceptance date and there are *n* amounts; when it is off, the first due date is the first scheduled date and there are still *n* amounts. Toggling the setting changes due dates, never the sum. After waivers and adjustments the schedule still sums to owed(O): an upward adjustment added to the latest scheduled amount, a reduction taken off the latest scheduled amounts first (*owner decisions, 8 Dec*). | When the setting is on, prepend a signup instalment to the *n* scheduled ones instead of moving the first, so the sum exceeds owed. *And, for the waiver part:* take a waiver off the earliest scheduled amounts. *And, for the upward part:* add an upward adjustment to the earliest scheduled amount. |
| **P11** | In a split: for every line, the shares across legs sum to the line's amount; applied(O, L) depends only on leg *L*'s receipts; completing all attempts of one leg leaves every other leg's outstanding unchanged; O is `paid` iff every leg's outstanding is 0. | Apply a leg's receipt to the obligation's total outstanding rather than to the leg's. |
| **P12** | progress(C) = sum over O of received(O) + unmatched receipts of C: money beyond a pledge counts in full (*owner decision, 8 Dec*). Issuing an obligation changes progress by 0; crossing the target changes no state and refuses nothing; a receipt after the target still increases progress. | Count owed (pledged) amounts of open obligations as progress. *Or:* close the collection when progress ≥ target. *Or:* cap each obligation's contribution at applied(O), so money beyond a pledge is left out. |
| **P13** | owed(O) is never below zero: a waiver or adjustment that would take it there is refused. An issued O is `paid` iff outstanding(O) = 0, so an obligation waived to exactly zero is `paid` (*owner decision, 8 Dec*; this replaced "iff owed(O) > 0 and outstanding(O) = 0"). A waiver reduces owed(O) and leaves received(O) unchanged; withdrawing it restores both. | Keep the old condition owed(O) > 0, so an obligation waived to zero with nothing received stays `open`. *Or:* record a waiver as a receipt (increase received instead of decreasing owed). |
| **P14** | Once a collection is `open`, its collector wallet address, asset and schedule options never change; an attempt's incoming payment is always on the address the collection had when it opened. | Allow the collector to be changed on an open collection and create later attempts at the new address. |
| **P15** | requested(attempt) = outstanding(O, L) at creation (or due now, when the payer chooses so, outside splits only: *owner decision, 8 Dec*); never more than outstanding; for a replacement after a partial, requested equals the remainder. | Request owed(O) on every attempt, ignoring what was already applied. |
| **P16** | Every total shown to any viewer (either guardian, the organiser, the collector) is recomputed from lines, waivers and receipts at read time; two viewers reading at the same moment see the same numbers; a second read after a receipt arrives shows it to all viewers. | Cache applied(O) on the obligation row at the time of the first receipt and read the cache afterwards. |
| **P17** | A `draft` obligation's lines can be changed; after `issue` a change is refused (only a waiver or a dated adjustment is allowed, and each is a record of its own). owed(O) after issue equals the sum of lines at issue minus waivers plus adjustments. | Allow line edits after issue without a record, so owed changes with no audit row. |
| **P18** | Applied money fills scheduled amounts oldest due date first: for any prefix of the schedule in due-date order, the amount filled is min(applied, the prefix sum). | Fill the newest scheduled amount first. |
| **P19** | Conservation at the collection: sum over O of received(O) + unmatched receipts = sum of the latest received amounts of all incoming payments on the collector's wallet address that reconciliation has seen; matching a receipt to an obligation moves it and never counts it twice. On a wallet shared by several collections the same holds per wallet, with the receipts held on the wallet added (*owner decision, 8 Dec*). | Drop receipts whose attempt cannot be found instead of recording them as unmatched. |
| **P20** | Reminder eligibility: a reminder is sent only when O is `open`, due now(O) > 0, no attempt of O is active, and C is `open`; eligibility is re-evaluated after a reconciliation read at the moment of sending. | Compute eligibility once when the reminder list is shown and send from that list. |
| **P21** | A read reporting a received amount lower than the stored receipt changes nothing and is logged. | Replace the stored amount with any value read, so a lower value reduces applied. |
| **P22** | A `created` attempt whose creation outcome is unknown ends `failed` only when a list taken after its requested expiry, and less than seven days after it, by the provider's own time carried in the list result, shows no request with its identifier (the seven-day bound stays: *owner decision, 8 Dec*); at any earlier time, when the list shows the request, or when the list carries no provider time, it does not end `failed`, and while it is `created` no other attempt can be created for the obligation. | Treat any empty list as proof that the creation never happened, regardless of when the list was taken. |

### Coverage

| Rule or case | Properties |
|---|---|
| F1 — request expires before approval; new request possible; nothing orphaned | P5, P6, P8 |
| F3 — partial payment credited once, remainder due | P3, P1, P15, P18 |
| F4 — same receipt seen twice, totals unchanged | P1, P2, P21 |
| Obligation state machine | P13, P17, P3 |
| Attempt state machine | P5, P6, P15 |
| One active attempt per obligation | P4 |
| Collector is an assigned role with its own wallet | P9, P14 |
| Signup payment as a collection setting | P10 |
| Due date blocks nothing; only close stops attempts | P8, P20 |
| Reconciliation from the receiving side | P1, P2, P6, P16, P19 |
| Receipt identity, applied once | P1, P2, P9 |
| Partial payments | P3, P18 |
| Payment after the attempt expired | P6, P7 |
| Split as independent legs | P11 |
| Fundraiser target as progress | P12 |
| Overpayment | P7 |
| Family total = sum of distinct receipts | P1, P16 |
| Owner decisions of 8 Dec (§8) | P8, P10, P12, P13, P15, P19, P22 |

## 7. What this note does not decide

- Refunds and their outgoing payments: tracked against the original receipt, authorised by the
  wallet's holder, outside these rules.
- Which Open Payments grants and which client the orchestrator uses, and how it reads incoming
  payments it did not create: the adapter contract that follows this note.
- Whether the orchestrator can list all incoming payments on a collector's wallet address with
  the access it holds. If it cannot, "unmatched receipts" (P19) can only be found by other means
  and the property is weakened to the payments it created. *Untested.*
- Reconciliation cadence, retry and backoff: operational, not a money rule, provided every read
  obeys P1–P2 and P21.

## 8. Owner decisions of 8 Dec 2026

The first build of the orchestrator's domain against this note found places where the rules were
silent or ambiguous; it stopped short of each and listed it (`harness/OPEN_QUESTIONS.md`). The
project owner decided eight of them on 8 Dec 2026. Each is now a rule in the section named, marked
*owner decision, 8 Dec*:

| Question | Decision | Where |
|---|---|---|
| Q3 | A scheduled amount is due **on** its due date. | §3 due now, P8 |
| Q4 | A cancelled obligation still accepts attempts for what is already due; scheduled amounts after the cancellation never fall due. | §3 states, §4 requested amount, P8 |
| Q5 | An obligation may be cancelled while an attempt is active; the attempt runs to its end and any receipt applies. | §3 states |
| Q6 | A waiver or adjustment that would make owed(O, L) negative is refused; an obligation waived to exactly zero counts as settled (`paid`). | §3 amounts and states, P13 |
| Q7 | A leg's attempt always asks for the leg's outstanding; paying only what is due now is offered outside splits only. | §4 requested amount, P15 |
| Q8 | A collector wallet may serve several collections; an unmatched receipt on a shared wallet is held on the wallet, in no collection's totals, until the organiser assigns it to one (dated, reversible). | §4 receipts, P19 |
| Q9 | A waiver (or a downward adjustment) reduces the latest scheduled amounts first. | §3 amounts, P10 |
| Q11 | A closed collection takes no new obligations: issuing on it is refused. | §2 states |

Decided in review of the domain, without changing a money rule (*decision*): the time by which a
lost creation is judged (§4, P22; contract §5.3 `providerTime`); an observation whose received
amount reached the requested amount under another status (§4); an observation in another asset
(§1); split shares that do not sum (§5).

**Decided by the owner on 8 Dec 2026, after the review.** The review left seven questions that
would each change or add a money rule; the owner answered them the same day. Each is now a rule,
marked *owner decision, 8 Dec*:

| Question | Decision | Where |
|---|---|---|
| What is due on one leg of a cancelled split? | Each leg accepts attempts for what is already due on it, independently, as an ordinary cancelled obligation does. | §4 requested amount, §5 a cancelled split, P8 |
| Where does an upward adjustment go in the schedule? | On the latest scheduled amount (the mirror of a waiver). | §3 amounts, P10 |
| May an obligation be issued with nothing owed? | No: issuing it is refused. | §3 states |
| Is money beyond a pledge fundraiser progress? | Yes: every distinct receipt counts, nothing capped. | §5 fundraiser, P12 |
| Which calendar day is "today"? | The UTC date. | §3 due now, P8 |
| Is the seven-day bound of the lost-creation rule (G1) needed? | It stays as written. | §4 attempt states, P22 |
| May a split's legs differ in asset? | No: they share the collection's asset; a split whose legs differ is refused. | §1 money, §5 |

Nothing is left open from the domain build.
