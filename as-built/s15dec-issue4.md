# S15dec — Draft issue 4 proved or refuted at the unpatched pin

Date: 2026-12-15 · Dassie revision: `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` (unpatched; upstream
`main` on this date)

## Built

- [`evidence/s15dec-issue4-proof.md`](../evidence/s15dec-issue4-proof.md): the upstream and
  duplicate checks, the source trace, the targeted test, the run at the unpatched pin, a verdict per
  claim of draft issue 4, the reproduction steps, and the corrected issue text to paste. The draft
  file `notes/dassie-issue-drafts.md` is unchanged.
- [`evidence/s15dec-issue4-logs/`](../evidence/s15dec-issue4-logs/): the run's steps, channels,
  statuses and log excerpts; the targeted test's output; the clean-state rerun's summary.
- [`harness/s15dec-issue4/`](../harness/s15dec-issue4/): `restore-test.patch` (one commit on
  `610efe75`: a `lose_data` helper in the peer crate's simulated network and six targeted tests),
  `repro.sh` (the dev-network run end to end) and `phrase.ts`, with a README.

## Found

- *Runtime observation:* upstream `main` is still `610efe75`; no issue or pull request covers a node
  restored from its phrase.
- *Source:* `crates/dassie-peer/src/node/settle.rs` lines 481–488 refuse any sequence but
  `settled_in + 1` (400); with no channel row the answer is 409 (line 479). The sender never drops a
  message (lines 428–458), and a channel with one on its way never closes.
- *Runtime observation, unpatched, Dassie's `two-hubs`:* after d5 was restored from its phrase, d6
  resent its sequence 8 and d7 its sequence 2, each refused 66 times in about 10 minutes; d5 ended
  both peerings with `ShortOfRoom`; a STREAM payment from it got no answer; a hub withdrawal from it
  worked. Put back from a copy of its data made at the stop, d5 applied both settlements within a
  minute, saw its holds again and paid.
- *Source and runtime observation:* over a hub the settlement message books nothing and the hub
  member scheme takes every one; the restored node's hub account listed none of the 1.803496 XRP of
  holds the hub showed toward it. So the draft's cause (the refusal makes the node short of room) is
  **not shown**; which of the stuck channel and the lost view of the holds keeps room short is open.
- *Source:* no node simulation loses a node's data, so no seed could be recorded; a targeted test
  stands in for it.

## Left

- What keeps the restored node's room short (claim 7 of the proof): needs a run that separates the
  stuck channel from the holds the restored node does not list, or a read of how a member's hub
  account learns holds toward it.
- Whether the restored node's hub account lists those holds again by itself after longer than the
  13 minutes watched.
- The corrected issue text is for the owner to review and file; nothing was filed or commented on.
- The Dassie worktree used was removed; its local branch `s15dec/issue4-restore-test` stays in the
  shared Dassie checkout's branch list (commit `0546edff`), and the patch is the kept copy.

## AI use
- Model and task: Claude Sonnet 5.5, then Claude Opus 5.5 after the session's model changed partway (Claude Code), asked to prove or refute draft issue 4 at the unpatched pin with the smallest reproduction, check upstream and duplicates, record verdicts per claim and a corrected issue text.
- Corrections: no person corrected it. It got these wrong on its own and fixed them: a recipient URL without `/.well-known/pay` (a parse error before any payment), a second `dassie setup` without `--passphrase-file` (the CLI refused it), line numbers it had estimated for two citations, and a STREAM payment left to hang 9 minutes before it was stopped.
- Usage: the app reported about 280,000 tokens of context in use near the end of the session; no token total or cost figure for the session was reported.
