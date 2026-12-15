# S3 chain — build and rehearse the optional chain collections

Date: 2026-12-15 · Dassie revision: 610efe75 plus the three patches in `patches/`

## Built
- `fixtures/s3-chain-trip.json`, `fixtures/s3-chain-deposit.json`.
- `Demo.collections/0` and the `ORCH_CHAIN`, `ORCH_COLLECTIONS`, `ORCH_FIXTURES` switches
  (`harness/orchestrator/config/runtime.exs`, `lib/orchestrator/demo.ex`); titles in `home_live.ex`.
- `harness/orchestrator/test/orchestrator_web/live/chain_test.exs`, fixture test counts updated.
- `evidence/s3-chain-build.md`, `evidence/s3-chain-logs/`, an optional section in `demo-script.md`,
  a line in `demo-checklist.md`.

## Found
- A periphery wallet (d9) works as collector with consent from another parent's wallet, credited
  once (runtime observation, gate 1).
- The chain ran twice from clean with the right totals, 2:56 and 2:35 phone-driven; it does not fit
  two minutes (runtime observation).
- The app cannot check the forwarded amount against the collected one (Q-A, by decision).

## Left
- Q18 (custody) is open. The extension is optional and not in the five-minute cut.
- Untested: a different asset for the second leg, two collections on d9 at once.

## AI use
- Model and task: Claude Sonnet 5.5, asked to build the S3 chain fixtures and switches, run gate 1 as collector on d9, and rehearse the chain twice from clean.
- Corrections: none by a person; it fixed its own errors (a macOS `sed -i` call, a nonexistent function in a draft test, feed and validator module paths).
- Usage: not reported by the tool for this session.
