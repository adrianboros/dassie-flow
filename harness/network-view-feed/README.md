# The network view's feed

`feed.ts` follows a running dev network and appends what it sees to one JSON-lines file in the
network view's event format ([`../../notes/network-view-events.md`](../../notes/network-view-events.md)).
The harness's recorder (`Orchestrator.NetworkView`) tails that file and writes the run log. The
feed reads only: it subscribes to each node's owner RPC over the dev server's IPC sockets, as Dassie's
dev server does for its dashboard (*source:* Dassie `apps/dev/src/collect.ts`), and never uses the
dashboard's control channel or its `Origin`.

| Source line | From | Keeps |
|---|---|---|
| `hop` | each node's `subscribePackets`, one line per packet sent to a peer | `from`, `to` (the node's own `destination_node`, named by `hop-naming.ts`; `null` and a `basis` when it reports none) and the sending node's own time. A packet's amounts are never written |
| `hub.op`, `hub.move` | each node's `subscribeHubEvents`: hold fundings (a settlement over a hub), withdrawals, and the node's own deposit/withdrawal moves | the hub event's own time |
| `xrpl.tx` | the dev XRP Ledger's WebSocket, for the demo nodes' accounts (from each node's `listLedgers`) | the ledger's close time |

Run it with Node 26 from a scratch directory (copy `feed.ts` and `hop-naming.ts` into it) set up as
[`../s2-1-stream-pay/README.md`](../s2-1-stream-pay/README.md) says (a `package.json` with
`"type": "module"`, and a symlink `node_modules` to Dassie's `tests/e2e/node_modules`):

    node feed.ts <state-dir> <feed.jsonl> <ws://… of the dev XRP Ledger | -> [d5 d6 d7 d8 d9 d10]

Give each run a new `<feed.jsonl>`: the recorder reads the file from its start, so an old file's
lines would enter the new run's log. Start the feed once every node answers its owner RPC: the
XRP Ledger accounts are read from the nodes once, at start.

Then start the harness with `ORCH_NV_FEED=<feed.jsonl> ORCH_NV_LOG=<run.jsonl>`
(see [`../orchestrator/README.md`](../orchestrator/README.md)) and open `https://localhost:<port>/view`.

`node --test harness/network-view-feed/` runs the naming test (a three-hop packet whose nodes' streams arrive in all six orders).

`replay_check.mjs <run.jsonl>` replays a recorded run log in Node (no browser, no harness) and prints the
number of events, the digest of the drawing operations and whether any operation lacks an event.
