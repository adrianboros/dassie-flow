# Scenario brainstorm: real-life collections and chains

Date: 2026-12-15 · Dassie revision: 610efe75602a6b7e6ecbf0b3de6605c39c51a8c5

## Built
- [`notes/scenario-ideas.md`](../notes/scenario-ideas.md): eight proposed scenarios (a parent's
  birthday kitty, a teacher's supply fund, parents → teacher → kindergarten, a two-currency
  excursion chain, an association treasurer chain, a split with a teacher leg, summer camp instalments, a
  refund), each with its topology, flow, what exists, what is missing, nearest demo scenario,
  hours, risks and what it adds; a list of gaps all chains share; questions for the owner; a
  recommendation.

## Found
- *Source / inference:* a chain needs no new engine: it is a second collection whose obligation's
  payer is the intermediary's wallet (`demo.ex` `payers/1`). What is missing is any link between
  the two collections.
- *Source:* no run in `evidence/` has a periphery node (d8, d9) as an Open Payments **receiver**;
  the teacher and parent collectors appear only in mock-backed tests. This one open question
  decides most of the person-as-collector scenarios; a 1 USD probe would settle it.
- *Source:* refunds are outside the money rules (`money-rules.md` §7); no scenario that needs them
  is buildable without an owner decision.
- Hours are inference. Nothing was run; no network was started.

## Left
- Owner: the questions at the end of the note (Q-A to Q-F, N1 for `custody-questions.md`).
- If the owner agrees, the probe into d9 is the first step; the note says what falls away if it fails.

## AI use
- Model and task: Claude Sonnet 5.5, asked to read the demo script, report, money rules, adapter
  and network notes, fixtures and `demo.ex`, and write the scenario brainstorm and this record.
- Corrections: none by a person yet; one internal fix (a fallback cross-reference to the wrong
  scenario) was made by the model while re-reading.
- Usage: not reported by the tool in this session.
