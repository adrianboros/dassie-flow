# S4.1d — Domain gate: review, planted faults, decisions applied

Date: 2026-12-08 · Code: `harness/orchestrator/` · Rules: `notes/money-rules.md` · Contract:
`notes/adapter-contract.md`. Nothing here ran against a Dassie node: every *runtime observation*
is of this repository's own tests (Elixir/ExUnit with StreamData, `mix test`).

**Labels.** *source* (a file here, by path), *inference*, *runtime observation* (a test run),
*decision* and *owner decision*.

## 1. Review of the code against the rules

Every module under `lib/orchestrator/` (domain, store, payments, provider, mock, fixtures, planted
faults) and every test was read against `money-rules.md` line by line.

### What was fine (*inference* from reading, confirmed by the tests named)

- **Attempt state machine** (`Ledger.transition/3`, `record_creation_result/3`,
  `resolve_lost_creation/4`, `fail_attempt/3`): exactly the transitions of §4 and contract §9:
  `created → open` on a create result or a list item with the attempt's identifier;
  `created → failed` on a refusal (`outcome: none`) or the G1 empty list; `open → receiving`;
  `open/receiving → complete` on `completed` (closed early included, G2) or received ≥ requested;
  `→ expired` on `expired` or `not_found`; `open → failed` only with a payer signal **and** a fresh
  `open` observation taken after it. A `receiving` attempt is never failed; a terminal attempt
  never moves. No extra transition was found.
- **Obligation**: stored states are `draft`, `open`, `cancelled`; `paid` is computed
  (`Totals.state/2`) and no function sets it (only the P3 planted fault does). **Collection**:
  `draft → open → closed`, no reopen; wallets snapshotted at open (P14).
- **One active attempt** per (obligation, leg): check and insert are one call inside the store
  process (`Store.transact/2`, `Ledger.reserve_attempt/4`).
- **Receipts**: one per incoming-payment URL; the amount is set to the level read, never added,
  never lowered (lower reads logged); reads of terminal attempts still update and apply; late
  receipts logged; unmatched receipts recorded.
- **Money arithmetic** on integers throughout (`String.to_integer`, `div`); no float in `lib/`
  except the one below. Totals are recomputed at each read; nothing caches a total.
- **Clock**: expiry is learned only from observations; the orchestrator's clock never ends an
  attempt.
- **Planted-fault macro**: in dev and prod builds no fault code is compiled. *Runtime observation:*
  the atom tables of every dev and prod `.beam` contain no planted-fault name, and
  `Payments`, `Ledger` and `PlantedFault` export none of `create_before_row`,
  `insert_attempt_unchecked`, `active?`, `with_fault`, `plant!` in dev and prod (they exist only in
  the test build).

### What was wrong, and what changed

| # | Finding | Change |
|---|---|---|
| R1 | **Tests passing for the wrong reason.** The planted-fault tests for P5, P6 and P8 passed because the property *crashed* (a failed match, a missing map), not because an assertion saw the property break (*runtime observation*). | `assert_fault_caught/2` now requires an `ExUnit.AssertionError`; the three properties assert instead of matching. |
| R2 | **Vacuous generators.** P22 never generated a list taken before expiry (0 of 100 cases); P13 never waived an unpaid obligation to zero; P11 never paid every leg, so "paid iff every leg" was tested on one side only; P7 rarely had no excess (*runtime observation*, by counting cases). | `assert_reached/2` counts the kinds of case each property reaches and fails if one is never reached (P1, P6, P7, P8, P10, P11, P12, P13, P19, P22); generators fixed. |
| R3 | **A rule with no code**: split shares summing to the line's amount (§5, P11) held only because the test generator made it so. | `Ledger.issue/4` refuses lines whose shares are missing or do not sum, and any non-integer or negative amount. |
| R4 | **Floats**: `add_waiver/3` accepted any `amount > 0`, a float included. | Guard `is_integer(amount)`. |
| R5 | **Asset mixing**: the observation's asset code and scale were dropped when parsed, so an amount in another scale would have been summed. | Observations keep their asset; one in another asset or scale is logged and changes nothing (rule added to §1). |
| R6 | **Reminder race**: eligibility was rechecked and the reminder recorded in two store steps. | `record_reminder/4` checks eligibility in the same step (P20's fault covers both). |
| R7 | `pay_as/3` asked a payer for the whole requested amount after a partial receipt (contract §6.1: at most what the request still expects), inviting excess. | Asks for requested − received. |
| R8 | The G1 list time came from the caller; nothing defined its source (Q2). | `providerTime` on the list result (§3 below). |
| R9 | Only the first planted fault per property was planted; the P5 and P8 alternatives would have survived, since no P5 case had a refused creation and the P8 test never reconciled through the adapter (*inference* from reading; the old tests were not run against them). | All alternatives planted; P5 adds a second guardian's refused attempt, P8 a reconciliation through the adapter after close. |
| R10 | No test checked totals after an unmatched receipt was matched (own fault O1 below survived). | P19 now matches receipts and checks conservation again. |

## 2. Owner decisions of 8 Dec applied

Each is in `money-rules.md` (marked *owner decision, 8 Dec*, gathered in its §8), in the code, and
tested (`test/orchestrator/owner_decisions_test.exs` and the properties named):

| Q | Decision | Code | Test |
|---|---|---|---|
| Q3 | due on the day | `Totals.due_now/3` | "Q3"; P8 tallies the due side |
| Q4 | cancelled obligations accept attempts for what is due | `Ledger.requested_amount/5` | property "Q4" |
| Q5 | cancel allowed with an active attempt | `Ledger.cancel/3` | "Q5" |
| Q6 | no negative owed; waived to zero is paid (P13 rewritten, new planted fault) | `add_waiver/3`, `add_adjustment/3`, `Totals.paid?/2` | P13, "Q6" |
| Q7 | leg attempts ask for outstanding only | `Ledger.requested_amount/5` | "Q7" |
| Q8 | shared wallets; unmatched receipts held on the wallet until assigned | `assign_receipt/4`, `unassign_receipt/3`, `Totals.held/2` | P19 (Q8), "Q8" |
| Q9 | waivers reduce the latest scheduled amounts first | `Schedule.reduce/2`, `Totals.schedule/2` | P10 (Q9), new planted fault |
| Q11 | no issuing on a closed collection | `Ledger.issue/4` | "Q11" |

## 3. Questions answered in review

- **Q1** (*source*: `fixtures/failure-cases.json`): the fixture was wrong; `case-two-guardians`'
  `expiresAt` is now a day after its `at`. The case replays (*runtime observation*).
- **Q10**: no amount other than outstanding or due now may be requested (already §4, P15). The
  `o-camp-off-a` read was wrong and now requests 90 and receives 45; `o-camp-on-a`'s 30 on its
  acceptance day is right under Q3. Both replay (*runtime observation*).
- **Q12**: rule text in §4 ("Received the amount, reported as something else"); `case-excess`
  step 5 corrected to `completed`, the status the contract gives.
- **Q2**: contract §5.3: the list result carries `providerTime`, the provider's own clock (on
  Dassie the HTTP `Date` header; *untested* whether a node sends it, see the contract); without it
  an empty list resolves nothing. Schema, example 05 (absent) and mock updated.
- After the fixture and schema changes, `node fixtures/validate.ts` reports all 8 files valid and
  `node notes/adapter-contract-examples/validate.ts` all 40 examples as expected (*runtime
  observation*, Ajv 8.20.0 from Dassie's workspace).

## 4. Planted faults

Procedure: `PLANTED_FAULT=<name> mix test --seed 7` plants one fault for the whole suite; the
fault's own property test must fail **by assertion**, and each fault's dedicated "is caught" test
(which re-plants it inside `assert_fault_caught/2`) must pass. *Runtime observation*, all 28:

| Fault | Property test that caught it | Tests failing in the whole suite |
|---|---|---|
| `p1_add_instead_of_set` | P1 | 22 |
| `p2_key_by_url_and_time` | P2 | 12 |
| `p3_paid_on_any_receipt` | P3 | 17 |
| `p3_outstanding_from_requested` (alternative) | P3 | 23 |
| `p4_check_then_insert` | P4 (N concurrent guardians) | 2 |
| `p5_delete_on_expiry` | P5 | 13 |
| `p5_create_before_row` (alternative) | P5 | 1 |
| `p6_skip_terminal` | P6 | 8 |
| `p7_no_cap` | P7 | 5 |
| `p8_refuse_when_overdue` | P8 | 8 |
| `p8_stop_reconciling_closed` (alternative) | P8, closed collection reconciled through the adapter | 1 |
| `p9_match_by_amount_and_time` | P9 | 9 |
| `p10_prepend_signup_instalment` | P10 | 3 |
| `p10_waiver_reduces_earliest` (Q9) | P10 (Q9) | 1 |
| `p11_leg_receipt_to_whole_obligation` | P11 | 2 |
| `p12_pledges_as_progress` | P12 | 2 |
| `p12_close_at_target` (alternative) | P12 | 2 |
| `p13_paid_needs_owed` (rewritten P13) | P13 | 2 |
| `p13_waiver_as_receipt` (now the alternative) | P13 | 4 |
| `p14_collector_change_after_open` | P14 | 1 |
| `p15_request_owed` | P15 | 5 |
| `p16_cache_applied` | P16 | 15 |
| `p17_edit_after_issue` | P17 | 1 |
| `p18_fill_newest_first` | P18 | 2 |
| `p19_drop_unmatched` | P19 | 4 |
| `p20_send_from_shown_list` | P20 | 2 |
| `p21_replace_with_any_value` | P21 | 4 |
| `p22_any_empty_list_fails` | P22 | 4 |

No fault survived; no fault-caught test failed under another fault.

### Faults of the gate's own

Ten source edits aimed at the code reviewed, each applied alone, the suite run, the edit reverted
(*runtime observation*):

| # | Fault | First run | Now caught by |
|---|---|---|---|
| O1 | a matched receipt is still counted as unmatched (counted twice) | **survived** | P19 (matching added) |
| O2 | closed early with less than requested → `expired` (against G2) | caught | adapter worked scenario |
| O3 | amounts due after a cancellation still fall due | caught | property Q4 |
| O4 | a lost creation is bound from an observation on any wallet | **survived** | `gate_test.exs` |
| O5 | a payer signal permits failing on an observation older than it | **survived** | `gate_test.exs` |
| O6 | the Q9 reduction ignores downward adjustments | caught | P10 (Q9) |
| O7 | one active attempt per obligation, ignoring the leg | caught (by a crash) | P11, now by assertion |
| O8 | an observation reporting another wallet is applied to the attempt | **survived** | `gate_test.exs` |
| O9 | a refused creation leaves the attempt `created` | caught | adapter worked scenario |
| O10 | received ≥ requested ignored unless the status says completed (Q12) | **survived** | `gate_test.exs` |

## 5. F1, F3, F4 by test

`test/orchestrator/failure_cases_test.exs`, through `Payments` and the mock adapter
(*runtime observation*, each passing): the same notification applied many times and reversed (F4);
the same request read five times and the collection reconciled three times (F4); a partial payment
of 10 of 25, expiry, a replacement asking for 15 (F3); a request expiring before any payment, a
new one allowed, nothing orphaned (F1); a payment learned of after its attempt was recorded
expired: counted once, excess 25 flagged, the attempt still `expired` (F1). Totals are asserted
after each step. The property tests P1–P3, P5–P7, P15, P21 check the same on generated cases.

## 6. Checks

*Runtime observation*, 8 Dec 2026: `mix test --warnings-as-errors` 104 passed (30 properties, 74
tests) under each of the seeds 0, 1, 42, 777, 2026, 4242, 99999 and 123456; `mix format
--check-formatted` clean; `mix compile --force --warnings-as-errors` clean in dev, test and prod;
`make check` (the repository's leak check) clean.

## 7. For the owner

Each would change or add a money rule, so the gate did not decide it; listed in `money-rules.md`
§8 and `harness/OPEN_QUESTIONS.md`: what is due on a leg of a cancelled split (refused meanwhile);
where an upward adjustment goes in the schedule; issuing with nothing owed; whether money beyond a
pledge is fundraiser progress; which calendar "today" is (UTC meanwhile); whether G1's seven-day
bound is needed; whether a split's legs may differ in asset.

*Later the same day:* the owner answered all seven; the answers and where they are in the rules
and the code are in `harness/OPEN_QUESTIONS.md` ("Left by the gate, answered by the owner") and
`as-built/s4-1d-answers.md`.
