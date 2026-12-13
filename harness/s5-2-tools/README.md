# Recording splits and settlement

Small tools used in `../../evidence/s5-2-d3.md`, `s5-2-f3.md` and `s5-2-d6.md` on a running
`kidgarten-demo` dev network (see `../../notes/demo-network.md`) with the orchestrator started as a
named Erlang node. They read; none of them changes a node or the harness, except `ctl.sh`, which
evaluates whatever Elixir expression it is given in the running harness.

| Tool | What it does |
|---|---|
| `hubevents.ts <state> <out> <dN> [...]` | Subscribes to each node's hub events (`subscribeHubEvents`, owner RPC over the dev server's IPC socket) and appends them as JSON lines with the local receive time; reconnects after a drop |
| `xrplwatch.ts <ws url> <out> <acct,...>` | Subscribes to the dev XRP Ledger's closed ledgers and the given accounts' transactions and appends every message as a JSON line |
| `[FOLLOW=1] xrpl.ts <ws url> <acct[,acct...]> [ledger_min]` | Prints the dev XRP Ledger's transactions of the given accounts (`account_tx`, paged) as JSON lines, oldest first; with `FOLLOW=1` also those of every account they name |
| `d6an.ts <hub-events.jsonl>` | Reduces a `hubevents.ts` log to D6's tables: hold fundings with their `settle:` ids, other hub operations by kind and signer, the nodes' own deposits and withdrawals, and hub account balances against floor 90 and ceiling 110 (XRP hub; signers 5, 6, 7 are d5, d7, d10). It reproduces `../../evidence/s5-2-logs/d6-d6-hub-analysis.txt` from `d6-hub-events.jsonl.gz` |
| `hev.ts <hub-events.jsonl> [-a] [-c]` | The same log one event per line (account events with `-a`, commitments and claims with `-c`) |
| `summ.ts <calls.jsonl>` | The harness's Open Payments call record, one line per call (status, amounts, state); made the `*-calls-summary.txt` files |
| `ctl.sh '<expr>'` | Evaluates an Elixir expression in the running orchestrator (`orch@<host>`, cookie `s52`) over Erlang distribution |
| `snap.sh <label> [oid]` with `snap.exs` | Prints a time and one obligation's attempts, receipts and totals per leg, through `ctl.sh` |

Run the TypeScript tools with Node 26 from a scratch directory set up as
`../s2-1-stream-pay/README.md` says (`hubevents.ts` needs Dassie's `@dassie/rpc`); the reducers
need nothing beyond Node.

    gunzip -c ../../evidence/s5-2-logs/d6-hub-events.jsonl.gz > hub-events.jsonl
    node d6an.ts hub-events.jsonl
