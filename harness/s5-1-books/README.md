# Reading a dev node's books, and paying as its owner

Small scripts used in `../../evidence/s5-1-d4.md`, `s5-1-d5.md` and `s5-1-f5.md` on a running
`kidgarten-demo` dev network (see `../../notes/demo-network.md`). They talk to each node's owner
RPC over the dev server's IPC sockets, as `../s3-2-routes/routes.ts` does. They are not part of
Dassie and change nothing in it, except where noted: `rpc.ts` can call any owner method, so it can
change a node's settings, and `opay.ts` sends a payment from the node's own funds.

| Script | What it does |
|---|---|
| `rpc.ts <state> <dN> <method> ['<json>']` | Calls one owner RPC method (names as in Dassie's `proto/dassie/owner/v1/transport.proto`, in camel case) and prints the answer as JSON. Write a `uint64` as `"123n"`. Used for `setPeerSettings` (fee and spread), `getSwapStatus`, `listIncomingPayments`, `listOutgoingPayments`, `quoteSend` |
| `books.ts <state> <dN> [regex]` | The node's non-zero ledger accounts (`listAccounts`, net = credits − debits, in the ledger's base units: 10⁻⁹ XRP or 10⁻⁹ USD here), each hub account (`getHubStatus`: balance, reserve, floor, ceiling, deposited, withdrawn, holds paying and taking) and the peer settings (fee, spread, `k`, swaps) |
| `opay.ts <state> <dN> <recipient> <ledger> <receive amount> [note]` | Quotes (`quoteSend`) and pays (`sendPayment`) as the node's owner, polls the outgoing payment until it ends, and prints the quote, the payment and the times |
| `run.sh <label> <from> <to> <recipient> <ledger> <amount>` | One recorded payment: `books.ts` for payer, payee and d5 before and after, `opay.ts`, then `routes.ts` over the payment's window. Needs `STATE` and `LOGS` set; writes `$LOGS/<label>.txt` |
| `links.ts <state> [since] [until]` | Per link of d5–d10 (node, incoming side and ledger → outgoing side and ledger): packets, the largest fulfilled amount in and out, reject codes, and the most money in flight at once (the sum of the amounts out of packets pending at the same time, from the trace's millisecond times, so an upper bound) |

Set up a scratch directory as `../s2-1-stream-pay/README.md` says (its `package.json` and the
`node_modules` symlink to Dassie's `tests/e2e/node_modules`), copy these files and
`../s3-2-routes/routes.ts` into it, and run them from there with Node 26.

    STATE=<dev state dir> LOGS=<log dir> ./run.sh d5-1 d8 d6 https://d6.localhost:<HTTPS port>/pay/dsusd hub-xrpl-testnet-dsusd+usd 1000000000
    node rpc.ts "$STATE" d5 setPeerSettings '{"settings":{"connectorFeePpm":10000,"fxSpreadPpm":0,"rebalancePpm":50000,"offerSwaps":true,"swapping":true,"swapTargets":[]}}'

`setPeerSettings` replaces all the settings at once: read them with `getPeerSettings` first and
send them all back.
