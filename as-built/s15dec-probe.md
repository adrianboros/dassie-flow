# 15 Dec probe — can a periphery node receive?

Date: 2026-12-15 · Dassie revision: `610efe75` plus the three demo patches (HEAD `ed5722dc` in a throwaway worktree)

## Built
- [`../evidence/s15dec-periphery-collector.md`](../evidence/s15dec-periphery-collector.md) and its logs in
  [`../evidence/s15dec-periphery-collector-logs/`](../evidence/s15dec-periphery-collector-logs/).
- [`../harness/s15dec-periphery-probe/`](../harness/s15dec-periphery-probe/): `receive.exs` (an Open Payments SDK
  client that resolves, gets a grant, creates and reads an incoming payment) and `pay_to.ts` (STREAM payer for given credentials).
- `../notes/scenario-ideas.md`, `../notes/demo-network.md` and `../notes/fixtures.md` updated with the result; the two
  `untested` labels in `../fixtures/directory.json` are now `runtime observation` (`fixtures/validate.ts`: all fixtures valid).
- No code in Dassie changed; the worktree and the network's state directory were removed.

## Found
- *Runtime observation:* **pass.** d9's `/pay/dsusd` resolved through the front door, took an incoming-payment grant and an
  incoming payment from an outside client, received 1.00 USD from d8 and reported it completed; the same into d8 from d9, and
  1.999950973 XRP into d10 for 1 USD sent from d9.
- *Runtime observation:* d8 → d9 also ran as a pure Open Payments payment by d8's own node (quote, outgoing payment), 1.06 s.
- *Runtime observation:* the 443 forwarder is not needed by an outside client; it is needed when a periphery node is the client.
- *Runtime observation:* the money sits on the receiving node's own owner book on the hub ledger; d5's owner books did not move.
- *Inference:* the harness's collector role at a periphery node should work (same calls) but was not run.

## Left
- The orchestrator as collector at d9 or d8, with a consent in a wallet; 25 USD cross-asset into a parent; d7 as a payer (S5), which
  the fallback would have tested had the probe failed.
- The hub balances of d5, d8, d9 move by amounts that include holds; not reconciled to the last digit.

## AI use
- Model and task: Claude Sonnet 5.5 (Claude Code), asked to run the periphery-receiver probe on a clean network, record it, and update the scenario note and fixtures.
- Corrections: no person corrected it. It got these wrong on its own and fixed them: a line-range splice that cut a module of `receive.exs` (a syntax error before any request), a zsh command held in a variable that ran nothing, and a first replacement that overwrote a sentence of the scenario note.
- Usage: the tool reported no token or cost figure to this session; none is recorded here.
