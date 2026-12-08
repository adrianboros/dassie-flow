# S4.1d answers — The owner's seven answers to the domain gate's questions

Date: 2026-12-08 · Dassie revision: not used (no node was run; the pinned revision is in
`README.md`)

## Built

The domain gate (`as-built/s4-1d.md`, `evidence/s4-1d-gate.md` §7) left seven questions that would
each change or add a money rule. The project owner answered them on 8 Dec 2026. Each answer is now
a rule in `notes/money-rules.md`, marked *owner decision, 8 Dec* (§8 lists them and where they
apply), is listed with what changed in `harness/OPEN_QUESTIONS.md` (R1–R7), and is in the code:

1. **A cancelled split's legs** accept attempts for what is already due on each, independently
   (before: refused). A leg's schedule is the obligation's schedule option applied to the leg's
   share (`Totals.schedule/3`); `Totals.due_now/4` gives a leg's due now; `Ledger.requested_amount/5`
   uses it once the obligation is cancelled. Q7 still holds: a leg's attempt never asks for due now
   by choice.
2. **An upward adjustment** adds to the latest scheduled amount (before: left out of the schedule,
   so it never fell due). `Schedule.raise/2`; `Totals.schedule/2` adds before it takes off.
3. **An obligation with nothing owed** is not issued: `Ledger.issue/4` refuses with `:nothing_owed`
   (before: issued and `paid` at once).
4. **Money beyond a pledge is fundraiser progress**: progress counts received, not applied
   (`Totals.progress/2`). `fixtures/validate.ts` recomputes progress the same way; the D10
   expectation's description no longer says "applied amounts only" (its numbers are unchanged:
   no D10 family pays beyond its pledge).
5. **"Today" is the UTC date**: `Ledger.utc_date/1` (before: the wall date of a time given with a
   non-UTC offset), used by `Ledger.reserve_attempt/4` and `Payments.start_attempt/3`.
6. **G1's seven-day bound stays**: no code change; marked in §4 and P22.
7. **A split's legs share one asset**: `Ledger.open_collection/3`, and `Ledger.put_collection/2`
   for a collection seeded open, refuse `{:leg_asset_differs, leg}`. A collector carries its
   wallet's `asset` (from `directory.json`); one whose asset is not known passes, and an
   observation in another asset is still never counted. The fixtures already obeyed this
   (`validate.ts` checks every collector wallet against the collection's asset).

Tests and planted faults (P8, P10, P12 changed; their properties in §6 rewritten):

- P8, split part: property "Q4 × Q7: each leg of a cancelled split…" with fault
  `:p8_leg_due_from_whole_obligation`.
- P10: the waiver property now also adds an upward adjustment first, with fault
  `:p10_raise_earliest`, and checks its cases reach a raised latest amount.
- P12: the first pledge is paid beyond its amount; fault `:p12_cap_progress_at_applied`.
- Tests for 3, 5 and 7, and Q7 on a cancelled leg, in `owner_decisions_test.exs`.

`notes/fixtures.md` ("Choices to challenge"), `harness/orchestrator/README.md` (fault table) and
a pointer at the end of `evidence/s4-1d-gate.md` §7 are updated.

## Found

- *Runtime observation* (this repository's tests, no Dassie): 111 tests (31 properties) pass with
  seeds 0, 1, 99, 4242, 123456; `mix format --check-formatted` and compiling with warnings as
  errors (dev and test) are clean; `node fixtures/validate.ts` reports all fixtures valid.
- *Runtime observation:* each new fault, planted for a whole run with `PLANTED_FAULT=<name>`,
  fails its own property, and its `assert_fault_caught` test shows the failure is an assertion,
  not a crash. The existing P8, P10 and P12 faults are still caught.
- *Inference:* adding upward adjustments before taking reductions off makes the schedule
  independent of the order in which the records were made, and it sums to owed because owed is
  never negative. A leg's schedule is rounded on its own, so the legs of one obligation can differ
  from the obligation's schedule by a few smallest units on a date.
- No answer conflicted with an earlier decision or made a property meaningless.

## Left

- Nothing open from the domain build.

## AI use

- Model and task: Claude Opus 5.5 (Claude Code), asked to apply the owner's seven answers to the money rules, the open-questions list, the code and its tests and planted faults, and to commit.
- Corrections: its first check for a split's leg assets refused a draft collection when it was put in the ledger; it narrowed the check to opening and to seeding an already-open collection.
- Usage: about 200k tokens of context at the end of the session; the plan's 5-hour window at 8% and US$8.31 of extra usage this month, as the app reports.
