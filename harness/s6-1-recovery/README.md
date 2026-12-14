# Independence, failure and recovery (D8, D9, F2, F6)

Tools used in [`../../evidence/s6-1-d8.md`](../../evidence/s6-1-d8.md),
[`s6-1-d9-f2.md`](../../evidence/s6-1-d9-f2.md) and [`s6-1-f6.md`](../../evidence/s6-1-f6.md) on a
running `kidgarten-demo` dev network (see `../../notes/demo-network.md`). None of them is part of
Dassie. Labels: *source* (Dassie `610efe75` with this repository's patches), *design choice*.

| File | What it does |
|---|---|
| `respawn.ts <saved line> <log> [KEY=VALUE ...]` | Starts again, detached, a process whose command line and environment `ps -E -ww -p <pid>` printed (macOS), from the Dassie checkout in `DASSIE_CHECKOUT`, with the given variables replaced (`KEY=` drops one). Used to bring a stopped node back on its own data, to restart parents with a new front door name, and to restart the front door with a new domain. *Design choice:* the dev server has no command to stop or start one node, and does not start again a node that exited (*source:* `apps/dev/src/environment.ts`, a node that exits is marked failed) |
| `grants.ts <state> <dN>` | The node's pending and approved grants: the first message of the owner RPC streams `subscribePendingGrants` and `subscribeGrants`. Prints interaction keys: redact before keeping |
| `domain_move.exs <ca> <door port> <cert> <key> <client port> <client key> <wallet address> <new domain> <receiver wallet> <dir>` | With the Open Payments Elixir SDK (`open_payments_elixir` 1.0.1) as an authenticated client: opens grants and an incoming payment on a parent's node under the front door, waits for the owner's approval of grant B (`<dir>/b.url`, the finish URL from the owner RPC `decideGrant`), waits for `<dir>/moved`, then reads and uses each under the old and the new name, waiting for `<dir>/c.url` on the way. One JSON line per step, tokens and keys left out. Adapted from `../s5-3-front-door/grant.exs` |
| `snap61.exs` | Evaluated in the running harness: the trip's totals, its families' state, attempts and receipts |
| `d9run.sh <label> <signal>` | d8 pays the school 20 USD; 4 s in, d5 gets the signal; then new payments from d8, d9 and d10 while d5 is down; books and the school's incoming payments before and after |
| `f6watch.sh <label> <payment id or ""> <max s>` | After d5 is started again: every 5 s, d5's peers, d9's uplink, a quote (no money moves) from d9 to the school and from d10 to the school, and an in-flight payment's state, until both quote |

Run the TypeScript and shell tools with Node 26 from a scratch folder set up as
`../s2-1-stream-pay/README.md` says, with `../s5-1-books/{books,opay,rpc}.ts`,
`../s3-2-routes/routes.ts` and these files copied in. `STATE` is the dev server's state folder,
`LOGS` a folder for the output, `HTTPS_BASE` 5000 plus the port offset, `DASSIE_CHECKOUT` the
patched Dassie worktree. The Elixir tools run as `../s5-3-front-door/`'s do (`snap61.exs` through
`../s5-2-tools/ctl.sh` with the harness started as a named node).

Traps found on the way:

- **Quotes are not free:** each `quoteSend` makes an incoming payment on the receiver. Polling every
  2 s made 157 empty ones on the school in 7 minutes and got 429 from it now and then.
- **`rpc.ts … listIncomingPayments` lists the newest 100** unless given `'{"limit":1000}'`.
- **`respawn.ts` reads the saved line simply:** it splits the environment at upper-case names
  (`NAME=`) and the command at spaces, so a lower-case variable is glued to the value before it and
  an argument with a space is split. Check the `DASSIE_` values it prints before relying on the
  node it started (*design choice;* the dev nodes' lines had neither).
- **`f6watch.sh` and `d9run.sh` were tidied after the recorded runs** (the port taken from
  `HTTPS_BASE`, labels corrected, a stop when d5's process is not found, the list's limit): the
  recorded watch logs print `d8uplink` and `q8` where the script now prints `d9uplink` and `q9`.
  The tidied copies were checked for syntax only, not run against a network.
- **Stopping a node by hand leaves the dev server's view stale** (it logs `dN exited with 137` and
  marks it failed), and a node started again by hand is not stopped by the dev server's SIGTERM:
  stop it by its PID.
