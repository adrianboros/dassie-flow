# Open questions from the domain build, and their answers

Questions the money rules ([`notes/money-rules.md`](../notes/money-rules.md)), the adapter
contract ([`notes/adapter-contract.md`](../notes/adapter-contract.md)) and the fixtures
([`notes/fixtures.md`](../notes/fixtures.md)) left open, found while building the orchestrator's
domain in [`orchestrator/`](orchestrator/). All twelve are now answered: eight by the project
owner, four in the domain gate's review ([`evidence/s4-1d-gate.md`](../evidence/s4-1d-gate.md)).
The gate's review left seven more for the owner; the owner answered them on 8 Dec 2026 too (at
the end). None is open.

**Labels.** *source* (a file in this repository, by path and section), *inference*, *runtime
observation* (of this repository's own tests; nothing here ran against a Dassie node), *decision*
and *owner decision*.

## Answered by the owner, 8 Dec 2026

Each is now a rule in `money-rules.md`, marked *owner decision, 8 Dec* (§8 there lists where), and
is in the code and its tests (`orchestrator/test/orchestrator/owner_decisions_test.exs` and the
property tests named).

| Q | Question | Decision | In the code |
|---|---|---|---|
| Q3 | Is an amount due on its due date or only after it? | Due **on** it: due now counts amounts due on or before today. | `Totals.due_now/3`; test "Q3", P8 |
| Q4 | May an attempt be created on a cancelled obligation? | Yes, for what is already due; amounts after the cancellation never fall due. | `Ledger.requested_amount/5`; property "Q4" |
| Q5 | May an obligation be cancelled while an attempt is active? | Yes; the attempt runs to its end and any receipt applies. | `Ledger.cancel/3`; test "Q5" |
| Q6 | May owed go below zero? What is an obligation waived to zero? | Below zero is refused; waived to exactly zero is `paid` (P13 rewritten). | `Ledger.add_waiver/3`, `add_adjustment/3`, `Totals.paid?/2`; P13 |
| Q7 | What is "due now" on one leg of a split? | A leg's attempt asks for the leg's outstanding; due now is offered outside splits only. | `Ledger.requested_amount/5`; test "Q7" |
| Q8 | Who owns an unmatched receipt on a wallet several collections share? | Shared wallets are allowed; such a receipt is held on the wallet, in no collection's totals, until the organiser assigns it (dated, reversible). | `Ledger.assign_receipt/4`, `unassign_receipt/3`, `Totals.held/2`; P19 (Q8) |
| Q9 | Which scheduled amounts does a waiver change? | The latest first (also a downward adjustment). | `Schedule.reduce/2`, `Totals.schedule/2`; P10 (Q9) |
| Q11 | May an obligation be issued on a closed collection? | No. | `Ledger.issue/4`; test "Q11" |

## Answered in the gate's review

**Q1. `case-two-guardians` asked for a request that had already expired.** *Source:* the case's two
steps were `at` `2026-12-20T09:00:00Z` with `expiresAt` `2026-12-13T08:00:00Z`; the contract
(§5.1) refuses an expiry that is not in the future. **Answer: the fixture was wrong**, not the
contract. Its `expiresAt` is now `2026-12-21T09:00:00Z`, a day after `at`, and the case replays as
written (*runtime observation:* `fixtures_test.exs`, "scripted case case-two-guardians").

**Q10. Two reads in `schedules.json` requested amounts the rules do not produce.** **Answer: no
other amount may be chosen**; the rules already say so (`money-rules.md` §4, "No other amount may
be chosen", and P15). `o-camp-off-a`'s read was wrong and is corrected: the request asks for the
whole outstanding 90 and 45 arrives (`status: receiving`), which still shows oldest-first filling
(30 + 15). `o-camp-on-a`'s request for 30 on its acceptance day was right once Q3 was decided: the
signup instalment is due that day, so due now is 30. Both reads now replay (*runtime
observation:* `fixtures_test.exs`, "schedules.json: the camp reads replay").

**Q12. An `expired` read with the whole amount received.** **Answer, as rule text**
(`money-rules.md` §4, "Received the amount, reported as something else"): a conforming adapter
reports such a request `completed` (contract §4, rule 2); if an observation says otherwise,
received ≥ requested still makes an active attempt `complete`, and a terminal attempt does not
move. The fixture `case-excess` step 5 is corrected to `completed` so that it is itself a message
the contract allows; the case replays as before (tested in `gate_test.exs`).

**Q2. By which clock is a list judged for the lost-creation rule (G1)?** **Answer, as contract
text** (`adapter-contract.md` §5.3): the list result carries `providerTime`, the provider's own
clock at its answer (on Dassie the HTTP `Date` header, whose presence is *untested*), and never
the adapter's or the orchestrator's clock. The orchestrator judges the list by it; a list result
without it resolves nothing and the attempt stays `created`. The schema and the example
`05-list-by-attempt.result.absent.json` carry the field; the mock supplies it, and can be started
without it (*runtime observation:* `attempts_test.exs`, P22 tests).

## Left by the gate, answered by the owner, 8 Dec 2026

Each would change or add a money rule, so the gate did not decide it. Each is now a rule in
`money-rules.md`, marked *owner decision, 8 Dec* (§8 there lists where), and in the code and its
tests (`orchestrator/test/orchestrator/owner_decisions_test.exs` and the property tests named).

| # | Question | Decision | Code before | In the code now |
|---|---|---|---|---|
| R1 | What is due on one leg of a cancelled split? (Q4 and Q7 meet here) | Each leg accepts attempts for what is already due on it, independently, as an ordinary cancelled obligation does. | refused with `{:owner_question, :cancelled_split_leg}` | `Totals.schedule/3`, `Totals.due_now/4`, `Ledger.requested_amount/5`; property "Q4 × Q7", P8 fault `:p8_leg_due_from_whole_obligation` |
| R2 | Where does an upward adjustment go in the schedule? | It adds to the latest scheduled amount, the mirror of Q9. | left out of the schedule (it never fell due) | `Schedule.raise/2`, `Totals.schedule/2`; P10, fault `:p10_raise_earliest` |
| R3 | May an obligation be issued with nothing owed? | No: refused. | allowed, `paid` at once | `Ledger.issue/4` (`:nothing_owed`); test "an obligation with nothing owed" |
| R4 | Is a family's money beyond its pledge fundraiser progress? | Yes: every distinct receipt counts, nothing capped. | no (progress counted applied) | `Totals.progress/2`; P12, fault `:p12_cap_progress_at_applied`; `fixtures/validate.ts` |
| R5 | Which calendar day is "today" for due dates? | The UTC date. | UTC for UTC times; the wall date of a time given with another offset | `Ledger.utc_date/1`, used by `Ledger.reserve_attempt/4` and `Payments.start_attempt/3`; test "today is the UTC date" |
| R6 | Is the seven-day upper bound of the lost-creation rule (G1) needed? | It stays as written. | the rule with the bound | unchanged; P22 |
| R7 | May a split's legs differ in asset? (from `notes/fixtures.md`, "Choices to challenge") | No: they share the collection's asset; a split whose legs differ is refused. | not checked (an observation in another asset was logged and not counted) | `Ledger.open_collection/3`, `Ledger.put_collection/2` (`{:leg_asset_differs, leg}`), a collector's `asset` from `directory.json`; test "a split whose legs' wallets differ in asset" |
