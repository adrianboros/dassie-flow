# S3 chain: build and rehearsal

Scenario S3, "parents pay the teacher, the teacher forwards to the kindergarten", as an optional
second collection for the demo of 18 December 2026. Built and rehearsed on 15 December 2026 on the
`kidgarten-demo` network, iOS Simulator with Safari. Labels: *source*, *inference*, *runtime
observation*. Logs: [`s3-chain-logs/`](s3-chain-logs/) (network-view runs, and the start time of each
leg; the harness's own recordings are left out because they hold stream credentials).

## Gate 1: a periphery wallet (d9) as collector. PASS (runtime observation)

Clean network, harness with a scratch one-obligation collection whose collector is d9's dollar
address, payer d8 with consent in a wallet in Safari. The harness created the incoming payment at
d9; d8's wallet showed one payment request, up to $27.77 for $25.00; after approval the transfer took
about 17–19 s and d9's incoming payment completed with 25.00 received. The report's totals went
24.2 → 25.0 USD once (credited once). Log: `g1-view.jsonl`.

## Gate 2: fixtures and code. PASS

- `fixtures/s3-chain-trip.json` (collection `chain-trip`: collector the teacher at d9; payers d8
  in DSUSD and d10 in XRP; 25 USD each; 50 in all) and `fixtures/s3-chain-deposit.json`
  (`chain-deposit`: collector the school at d6; one obligation "Trip deposit, class of Tomas",
  payer the teacher's wallet at d9, 50 USD typed in the fixture).
- Code: `Demo.collections/0` reads the demo config; the default is still the ten-minute script's
  four. Switches: `ORCH_CHAIN=1`, `ORCH_COLLECTIONS`, `ORCH_FIXTURES`. The home screen titles the
  two collections S3a and S3b. No other screen changed.
- Checks: fixtures validate (10 files, 90 obligations, 7 wallets); `mix format`, `mix compile
  --warnings-as-errors` clean; `mix test` 166 passed, planted-fault tests included, plus five new
  tests (`chain_test.exs`): default is four, chain on is six, one wallet collects A and pays B with
  each receipt counted on its own side, and a forward of a different amount than was collected is
  not noticed.

## Gate 3: two rehearsals from clean. PASS (runtime observation)

Each from a new state directory, a fresh network (up in about 37 s), wallets logged in before.

| Leg | Run 1 | Run 2 |
|---|---|---|
| A1: d8 → d9, 25 USD, same asset | 43 s (transfer ~18 s) | 36 s |
| A2: d10 → d9, XRP for 25 USD | 57 s (transfer ~27 s) | 49 s |
| B: d9 → d6, 50 USD, same asset | 55 s (transfer ~32 s) | 55 s |
| First tap to last credit | 2 min 56 s | 2 min 35 s |
| Totals | A 50.00 / B 50.00 | A 50.00 / B 50.00 |

Quotes: A2 sent 50.106 XRP (run 1) and 50.130 XRP (run 2) for 25 USD, about 0.2–0.3 % over spot;
B's approval was "up to $55.55" for 50.00. The view logs replay with no unplaced hop (run 1 digest
2485715c, run 2 d9f266d2).

## Does it fit two minutes? No (runtime observation)

All three payments took 2:35 to 2:56 phone-driven. A fit: B alone (about 55 s) plus the totals, or
A with one payer plus B (about 1:40). The demo script says so.

## Findings

- A same-asset 50 USD payment worked, and XRP into a periphery node's dollars worked; both were
  untested before today.
- Q-A (owner decision): the app cannot check B's amount against A's. The test records that a forward
  of 25 against 50 collected is not noticed.
- Q18 stays open: a person who collects and forwards others' money is a custody question.
- Wallet tabs turn into "An app asks for access – Approved" after approval; the approval page's
  button did not open a new tab in the Simulator (the waiting page moves on by itself).

## What broke while building

The feed process needed a `package.json` and a `node_modules` link in a scratch copy; wallet login
typing lost characters when typed too soon (wait ~12 s after load); the first test draft called a
function that does not exist. None reached the committed code.

## Untested

More than one collection on d9 at once (the shared-wallet rule forbids it); a different asset for B;
the chain inside the five-minute cut.
