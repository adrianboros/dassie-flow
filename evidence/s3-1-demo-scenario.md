# S3.1 run log: the `kidgarten-demo` scenario, two clean starts and two payments each

The demo scenario (see [`../notes/demo-network.md`](../notes/demo-network.md)) started twice in a
row from a clean state, and in each run a test payment reached the school node (d6, DSUSD) and the
association node (d7, XRP). Labels: **source**, **inference**, **runtime observation** (this run).

**Revision.** Dassie `610efe75` with [`../patches/demo-scenario.patch`](../patches/demo-scenario.patch)
applied (local branch commit `042add3c`), 8 Dec 2026, macOS, Node 26. Logs in
[`s3-1-logs/`](s3-1-logs/); home directory paths in them are shortened to `~`.

## Command (both runs)

    node --run dev -- --scenario kidgarten-demo --state-dir ~/dassie-dev/s3-1-demo --port-offset 21000 --no-proxy --headless

Run 1 on a new, empty state directory; run 2 on the same directory after run 1 was stopped.

## Run 1 (runtime observation, [`s3-1-logs/run1.log`](s3-1-logs/run1.log))

- Log: `kidgarten-demo founds its hub on a new fake ledger … its nodes start from scratch`,
  `starting kidgarten-demo from scratch`, the front door's `front door serving
  domain=kidgarten.localhost`, then `info kidgarten-demo is running` about 2 minutes after the
  command. On the way, d1–d4 warned that the hubs' escrows were "not set up yet" / "not set up as
  its rules say" (and d1 once "cannot fund the escrow: the XRP scheme cannot pay now:
  Unavailable"); the S2.2 `two-hubs` log has the same warnings, and the foundings ended `FOUNDED`
  (below). **Inference:** transient, while the escrow's ledgers close.
- About 75 s later: d5 `peers: 5` (d6, d8, d9 over `hub-xrpl-testnet-dsusd`; d7, d10 over
  `hub-xrpl-testnet-xrp`), both of its hub accounts "in sync; 4 of 4 validators answering"; d6, d7,
  d8, d9, d10 each one peer, d5; d1–d4 `peers: 0`. d8, d9, d10: "a periphery node", uplink d5
  "connected", relay `hmmdxbxz…` at `https://localhost:31300` "connected", and two addresses,
  `<ID>.dassiepay.net` and `<ID>.kidgarten.localhost`.
- **Sponsor:** d1's `listHubFoundings` returned 2 foundings, both stage 5 (`FOUNDED`); d2 and d5
  returned none ([`../harness/s3-1-hub-foundings/`](../harness/s3-1-hub-foundings/)). d5's `hub
  status` named the XRP hub `fc39047e…` and the DSUSD hub `d2d9b921…`, 100 of each deposited.
- **Front door:** `GET https://w6rppvwe….kidgarten.localhost/.well-known/pay` through
  `127.0.0.1:31300` → 200, `publicName` d8, `id` and `authServer` under that name; `/pay/xrp` → 200;
  `/pay/usd` → 404; `nosuchnode.kidgarten.localhost` → 404. The same name with `:31300` in the URL
  → 421 "this front door does not serve that name".
- **Wallet addresses:** d5 `/pay/xrp` and `/pay/dsusd` 200; d6 both 200 (`/pay/dsusd` assetCode USD);
  d7 `/pay/xrp` 200, `/pay/dsusd` 404; `/.well-known/pay` assetCode XRP on d5, d6, d7.

### Payments (run 1, [`s3-1-logs/run1-payments.txt`](s3-1-logs/run1-payments.txt))

| Payment | Script output | Payer before → after | Payee before → after |
|---|---|---|---|
| Parent 1 d8 → school d6, 1 DSUSD from `hub-xrpl-testnet-dsusd+usd` | `sent 1000000000 of 1000000000` | d8 DSUSD 99.99998 → 98.99996 | d6 DSUSD **99.99998 → 100.99996**; its DSUSD hub ledger 97.79998 → 98.79996 |
| Parent 3 d10 → association d7, 1 XRP from `hub-xrpl-testnet-xrp+xrp` | `sent 1000000000 of 1000000000` | d10 XRP 999.99997 → 998.99996 | d7 XRP **999.99997 → 1000.99995**; its XRP hub ledger 97.79998 → 98.79996 |

- **Route (runtime observation and inference):** the destinations were
  `test.das.<d6 ID>.stream-…` and `test.das.<d7 ID>.stream-…`. d8 and d10 have one peer each (d5),
  and so do d6 and d7; d5's packet counter went from 0 to 29 Prepares forwarded after the first
  payment and to 36 fulfilled after both. **Inference:** both payments went parent → d5 → recipient,
  each within one hub, so d5 forwarded without converting.
- After the payments d5's peer lines read "owes the node 0.3 USD" (d6), "the node owes 0.241666
  USD" (d8), "owes the node 0.273611 XRP" (d7), "the node owes 0.248611 XRP" (d10); the rest had
  been settled over the hubs during the payments (status in
  [`s3-1-logs/run1-status-after.txt`](s3-1-logs/run1-status-after.txt)).
- Stopped with `kill -TERM` on `dev.pid`: `stopping…`; after 15 s no `dassie daemon`, fake ledger,
  front door or dev server process was left, and the state directory kept `data`, `front-door`,
  `scenario.txt`, `tls`.

## Run 2 (runtime observation, [`s3-1-logs/run2.log`](s3-1-logs/run2.log))

- Same start lines as run 1, "starting kidgarten-demo from scratch" included, on the used state
  directory; `is running` again after about 2 minutes. The front door's relay ID was the same
  (`hmmdxbxz…`): its key in `front-door/` was kept.
- About 80 s later ([`s3-1-logs/run2-status-before.txt`](s3-1-logs/run2-status-before.txt)): the
  same peerings as run 1, the same node IDs, and the starting balances again (d6 99.99998 DSUSD, d7
  999.99997 XRP, no peer owing anything): run 1's payments were gone. d1 again listed 2 foundings
  at `FOUNDED`.
- Front door: `/.well-known/pay` through it → 200 for d8, d9, d10; `nosuchnode` → 404.

### Payments (run 2, [`s3-1-logs/run2-payments.txt`](s3-1-logs/run2-payments.txt))

| Payment | Script output | Payer before → after | Payee before → after |
|---|---|---|---|
| d8 → d6, 1 DSUSD | `sent 1000000000 of 1000000000` | d8 DSUSD 99.99998 → 98.99996 | d6 DSUSD **99.99998 → 100.99996** |
| d10 → d7, 1 XRP | `sent 1000000000 of 1000000000` | d10 XRP 999.99997 → 998.99995 | d7 XRP **999.99997 → 1000.99994** |

d5 then showed 45 Prepares forwarded, 35 fulfilled, 9 rejected, 1 expired; d9 took none
([`s3-1-logs/run2-status-after.txt`](s3-1-logs/run2-status-after.txt)). Stopped as in run 1;
no process left.

## What was not explained or not tried

- The receiver's address for d6 ended in `stream-xrpl-testnet-xrp`, the XRP owner book's, though
  the money arrived in d6's DSUSD hub ledger; for d7 it ended in `stream-hub-xrpl-testnet-xrp`.
  **Not traced:** which ledger `createIncomingPayment` with no arguments picks and why. The S2.2
  `two-hubs` run saw a DSUSD node count a DSUSD payment as XRP in a similar way.
- The script prints `delivered undefined` (the STREAM client exposes no delivered total here); the
  delivered amounts above are the payees' balances.
- Payment rejections (5–9 per run on d5) were not read packet by packet; each payment still
  completed. **Inference:** STREAM's probing and rate discovery, as in S2.2.
- Not tried: a cross-asset payment (XRP parent → school), Parent 2 (d9) paying, a payment from a
  parent's wallet page or over Open Payments through the front door. These are the next session's
  paths.
