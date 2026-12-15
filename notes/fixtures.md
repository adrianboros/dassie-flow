# Fixtures: what they are and how they map to scenarios and properties

The fixture files in [`../fixtures/`](../fixtures/) are the application-layer data of the demo:
synthetic organisations, people, collectors, families and obligations, plus the scripted reads
that stand in for simulated payers and the cases the failure tests replay. They are the seed data
of the harness, and are readable without it. This note says what is in them and why; the files'
format is [`fixtures.schema.json`](../fixtures/fixtures.schema.json).

**Labels.** *source* (a file in this repository or Dassie at the pinned revision, by path),
*inference*, *runtime observation* (with the note or evidence file that records it), and *design
choice* (a choice made here, open to challenge; not a fact about Dassie). Which of the 22
properties (P1–P22) and failure cases (F1–F6) are meant is as defined in
[`money-rules.md`](money-rules.md). The demo scenarios D1–D10 are named below on their own terms.

## Format

- **One set, several files.** Each file declares `fixtures: "fixtures/1"`, an `id`, a description
  and `serves` (scenarios, failure cases, properties). Ids are unique across the set and files
  refer to each other by id (a wallet in `directory.json`, a family in `d2-school-trip.json`).
  Cross-file references and sums are checked by `validate.ts`, not by the schema (*design choice*).
- **Amounts** are integer strings in the asset's smallest unit, at scale 9 (*source:*
  `notes/ledger.md`; the same shape as the adapter contract's amount). `"25000000000"` is 25
  whole units. The collection's asset is the asset of its collector's wallet address
  (*source:* `money-rules.md` §1); the validator checks it.
- **Obligations** carry lines (a seat, a discounted seat, a pledge; an opaque `participant`
  reference, never a name), a chosen schedule option and the scheduled amounts and dates that
  follow from it. The sums of lines and schedule must agree (P10, P17). A part's amount is
  `floor(total × weight ÷ sum of weights)` with the last part taking the remainder (*design
  choice*; `money-rules.md` says only that the parts sum to the whole).
- **Payers.** `payer.mode` is `live` (the family pays from a wallet of the demo network, and
  `expectedReceived` says what the receiving side should then report) or `simulated`
  (`simulation.reads` is what the mock adapter answers: one read per step, in `order`, with a
  cumulative `receivedAmount`, as a receipt is a level and not an increment, *source:*
  `money-rules.md` §4).
- **Expectations** give collection totals after a given `order`; the validator recomputes them
  from the lines, waivers and reads with the formulas of `money-rules.md` §3 and §5, so they are
  checked, not asserted.
- **Cases** (`failure-cases.json`) are step lists: `createAttempt`, `observe`, `closeCollection`,
  each with the state expected after it (attempt states, received, applied, outstanding, excess,
  obligation state, or a refusal). The validator replays them against a small reference model, so
  a case that contradicts the rules fails validation.
- **Nothing real** (*design choice*, enforced by the validator and the schema): display names
  match `Guardian F01-A`, `Teacher T1`, `Organiser O1`; organisation names begin `Synthetic`;
  every address is a `localhost` name; no email, phone number or key material.

## Wallets: from the demo network, not invented

`directory.json` holds seven wallet addresses, each a wallet address that
[`demo-network.md`](demo-network.md) records, at port offset 21000. The validator requires each
address's host to appear in that note.

| Id | Address | Label |
|---|---|---|
| `w-school-dsusd` | `https://d6.localhost:26006/pay/dsusd` (USD, scale 9) | runtime observation |
| `w-school-xrp` | `https://d6.localhost:26006/pay/xrp` (reports XRP; reached over the DSUSD hub, so d5 and d6 each convert: `../evidence/s5-4-gate.md`, Q16) | runtime observation |
| `w-assoc-xrp` | `https://d7.localhost:26007/pay/xrp` | runtime observation |
| `w-p1-xrp` | Parent 1 (d8) `/pay/xrp` under `kidgarten.localhost` | runtime observation |
| `w-p3-xrp` | Parent 3 (d10) `/pay/xrp` under `kidgarten.localhost` | runtime observation |
| `w-p1-dsusd` | Parent 1 (d8) `/pay/dsusd` | runtime observation (resolved, received 1 USD from d9: `../evidence/s15dec-periphery-collector.md`) |
| `w-p2-dsusd` | Parent 2 (d9) `/pay/dsusd` | runtime observation (resolved, received 1 USD from d8: same evidence) |

The two DSUSD parents' addresses were untested until the 15 Dec probe, which resolved both and paid
both; `directory.json` is the one place to change if one answers differently later.

## Collectors

The collector is a role with its own receiving wallet and must work as a school, a teacher or a
parent (*owner decision*, as `money-rules.md` §1 records it). The demo network has a school node,
an association node and three parent nodes, and no teacher node. So (*design choice*):

- the **school** is `d6`'s DSUSD address (and its XRP address, for the split);
- the **teacher** is a second role for Parent 2's node (`d9`, DSUSD; the address received 1 USD in the 15 Dec probe);
- the **parent** is a second role for Parent 1's node (`d8`, XRP, the observed address).

Where one node plays two roles, no family pays itself: in `collector-variants.json` the live
payer of each variant is another node (Parent 1 for the school and teacher collections, Parent 3
for the parent's). A teacher or parent collector at a node of its own would be better evidence
for P9; it costs two more nodes in the scenario and is left to whoever extends the network.

## What serves what

| File | Scenarios | Failure cases | Properties | What the file gives |
|---|---|---|---|---|
| `directory.json` | D7, and the wallets of all | — | P9, P14 | the three parents' front-door addresses to resolve (D7), the collectors, the wallets |
| `d2-school-trip.json` | **D2**, D8 | F1, F3 | P1, P3–P5, P7–P9, P15, P16, P18–P20 | 20 families (5 with two seats, the second discounted; some with two guardians); 3 live payers (Parents 1, 2, 3), 17 simulated: 7 pay in full, 1 pays part and stays so, 1 pays part, its request expires, and a replacement pays the remainder, 1 whose request expires with nothing paid, 7 never start (the reminder list). Expected end totals: owed 600, received 345, outstanding 255, 11 paid of 20 |
| `collector-variants.json` | D2 | — | P4, P9, P14, P17, P20 | the first small slice (two families; one with two guardians, two seats, the second discounted; one left unpaid) once per collector kind, as **draft** collections so a test can open them or switch the collector |
| `schedules.json` | — | — | P10, P13, P17, P18 | two winter-camp collections, identical but for the signup-payment setting; each has a 3-weekly and a 6-monthly obligation of 90; one pays 30 at signup and one pays 45 against 30+30+30 (oldest first) |
| `d3-split.json` | **D3** | F1 | P4, P5, P11, P12 | one expense of 30 per family, 25 to the school's leg and 5 to the association's; family A (live, Parent 3) has the gift leg's request planned to expire (`plannedFailure`); family B pays both. Both legs are XRP, so the collection has one asset |
| `d10-fundraiser.json` | **D10** | — | P7, P12, P19 | target 1,000 units; 12 pledges totalling 1,010; paid 725 (some in half, one nothing); progress 725 below the target, then 1,025 after one receipt nobody asked for, and the collection stays open |
| `network-payments.json` | **D1**, **D4**, **D5**, **D6**, D7, **D9** | — | P9, P14, P15 | D1 Parent 3 → association (XRP → XRP); D4 Parent 3 → school (XRP → DSUSD); D5 Parent 1 → school through the Kidgarten node; D6 thirty obligations of 5 to pay until a settlement request shows; D9 two obligations, one per uplink configuration |
| `failure-cases.json` | — | **F1**, **F3**, **F4** | P1–P8, P15, P18, P21 | eight scripted cases (below) |

The scenarios, restated: **D1** a parent pays an association from their own node; **D2** a group
collection for one trip; **D3** one expense split between two beneficiaries, each leg standing or
failing on its own; **D4** a payment whose asset differs from the recipient's; **D5** a payment
forwarded by the Kidgarten node for a fee; **D6** payments run until peers ask to settle; **D7**
the parents' wallet addresses reached under the front door's name; **D8** the app replaced
mid-collection (use the state after `order` 16 of the trip as the checkpoint, and compare);
**D9** a payment while the Kidgarten node is down, with one uplink and with two; **D10** a
fundraiser whose target is progress and not escrow.

D8 and D9 need data only for the payments and the checkpoint; what they prove depends on the run,
not the fixture. The same holds for D4 to D7: the fixture is the payment, the evidence comes from
the network.

### The scripted cases

| Case | Steps | Serves |
|---|---|---|
| `case-f1-expiry` | request, it expires, a new request, it completes | F1; P5, P8, P15 |
| `case-f1-late-receipt` | request expires with nothing; a later read shows 10 received on it | P6 |
| `case-f3-partial` | 10 of 25 received, the same read again, expiry, a replacement for 15, completes | F3; P1, P3, P15, P18 |
| `case-f4-duplicate-receipt` | the same read three times (two workers), then complete, read twice | F4; P1, P2 |
| `case-lower-read` | 10 received, then a read of 4 | F4; P21 |
| `case-two-guardians` | two guardians create at once, after the due date | P4, P8 |
| `case-close` | collection closes with 10 received; a higher read still counts; a new attempt is refused | P8 |
| `case-excess` | a replacement completes, then a late read of 25 on the expired first attempt: applied 25, excess 25 | F1; P6, P7 |

### Corrected by the domain gate (8 Dec 2026)

Three fixtures disagreed with the rules or the adapter contract and were corrected
(`harness/OPEN_QUESTIONS.md`, Q1, Q10, Q12; `evidence/s4-1d-gate.md`):

- `case-two-guardians` asked for an `expiresAt` a week before its own `at`, which the contract
  refuses; it is now a day after `at`.
- `o-camp-off-a`'s read requested 45, an amount the rules never ask for; the request is now the
  whole outstanding 90, of which 45 arrives (`receiving`), still filling 30 + 15 oldest first.
- `case-excess` step 5 reported `expired` for a request that had received its whole amount, which
  the contract reports as `completed`; it now says `completed`.

## Choices to challenge, and what is not covered

- **A split's legs share one asset** (*design choice*). `money-rules.md` §1 gives a collection one
  asset and §5 gives each leg its own wallet; it does not say whether two legs may be in different
  assets, as the school's DSUSD address and the association's XRP address are. The fixture avoids
  the question by using the school's XRP address and the association's. The rules now settle it:
  a split's legs share the collection's asset, and a split whose legs differ is refused
  (*owner decision, 8 Dec*, `money-rules.md` §1 and §5).
- **Parent 3 is a live payer in D2 and pays XRP to a DSUSD collector** (*design choice*, so
  that one run of the trip also exercises a cross-asset payment). Its `expectedReceived` is the
  full amount in the collection's asset; the quote and spread belong to D4's evidence.
- **"€1,000" is 1,000 whole units of the collection's asset**: test money with no currency
  meaning (*design choice*).
- **Dates** are fixed in December 2026 and the cases carry their own timestamps; a test should
  use a controlled clock, never the real one.
- **Receipt identity in simulated reads** is the attempt id; the mock adapter makes the
  incoming-payment URL from it. The one receipt with a URL of its own is the unmatched one in
  `d10-fundraiser.json` (a made-up `localhost` URL on the association's node).
- **D6's amount (5 units each, 30 payments) is a guess**: no source gives the size at which
  Dassie peers ask to settle. The run records whether the thirty were enough (*untested*).
- **Not covered:** refunds and refund execution (`money-rules.md` §7), a waiver in use (the
  field exists; no obligation uses one, so P13 needs a test-built case), reminders as data
  (derived from state), and an unmatched receipt in the failure cases.
