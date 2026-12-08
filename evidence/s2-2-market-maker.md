# S2.2 run log: `market-maker`

The scenario a market maker runs against: two hubs, an XRP/DSUSD pool, a core node and a periphery
node pinned to it. Only the scenario was run, not `dassie market-maker`. Labels: **source**,
**inference**, **runtime observation** (this run).

**Revision.** Dassie `610efe75`, 8 Dec 2026, macOS, Node 26.13.0. Logs in
[`s2-2-logs/`](s2-2-logs/) (`market-maker-*`); screenshot `s2-2-screenshots/market-maker-dashboard.jpg`.

## Setup

- **Command (runtime observation):**
  `node --run dev -- --scenario market-maker --state-dir ~/dassie-dev/s2-2-market-maker --port-offset 20000 --no-proxy --headless`
  (new state directory). Log: [`s2-2-logs/market-maker-run.log`](s2-2-logs/market-maker-run.log): "founds
  its hub on a new fake ledger … start from scratch", `info market-maker is running` about 90 s
  after the command; a WARN from d1, "the hub's escrow is not set up yet … cannot fund the escrow: the
  XRP scheme cannot pay now: Unavailable", cleared by itself, followed by the usual "escrow is not
  set up as its rules say" warnings of d1–d4 for both hubs (two hub IDs this time).
- **Scenario (source:** `scenarios.ts`, `market-maker`; `spec/areas/dev.md#scenarios`,
  `spec/areas/rate-feed.md#market-maker`):** d1–d4 validate and found an XRP hub and a DSUSD hub (d1
  sponsors); **d5** is a core node (the only bootstrap node) in both hubs, with the owner books of XRP
  and DSUSD, most of its value in XRP; **d6** is a periphery node, uplink pinned to d5, in both hubs
  too. The fake ledger's issuer makes an XRP/DSUSD pool at the start (config: 50,000 DSUSD, trading
  fee 500) and mints d5 and d6 each 25 DSUSD.
- **Ready (runtime observation):** after `is running` plus about 50 s both d5 and d6 had accounts in
  both hubs ("4 of 4 validators answering" each), and each peered the other over both hubs.

## State (runtime observation: [`market-maker-status-before.txt`](s2-2-logs/market-maker-status-before.txt), [`market-maker-hub-status.txt`](s2-2-logs/market-maker-hub-status.txt))

| | d5 (core) | d6 (periphery) |
|---|---|---|
| Role line | "a member of the network, in its core, listed by 1 of 1 bootstrap nodes; peers: 1" | "a periphery node: it registers with no bootstrap node, and reaches the network through its uplinks" |
| Uplinks | – | d5 at `https://d5.localhost:25005`, connected |
| Peer | d6 over `hub-xrpl-testnet-dsusd` (credit 0.475 USD) and `hub-xrpl-testnet-xrp` (0.475 XRP) | d5, same two |
| Balances | 999.99995 XRP; 24.99998 DSUSD | the same |
| XRP hub ledger / account | 97.79998 / 97.32498 XRP | 97.79998 / 97.32498 |
| DSUSD hub ledger / account | 22.79998 / 22.32498 DSUSD | 22.79998 / 22.32498 |
| Address | `https://d5.localhost:25005/` | `https://eudgrduec….dassiepay.net/ (Open Payments only)`; wallet at `https://localhost:25006/` |
| Relay | – | "none (DASSIE_RELAY names none), so Open Payments clients cannot reach the node" |
| Rate feed | answering at `127.0.0.1:26005` | – |

- **Dashboard (runtime observation):** six nodes; d5 and d6 joined by a line.
- **Hubs (runtime observation):** d5's `hub status` shows two hubs (XRP hub ID `0e7a3590…`, DSUSD hub ID
  `7b3bb993…`); it deposited 100 XRP and 25 DSUSD; the target per hub is 100 (the default), so d5 holds
  far under it in DSUSD (22.3 of 100) with no move made at this point.
- **The pool (not observed):** the log does not mention it, and the fake ledger's port (`30210` is the
  rates server) gave "not found" to a plain request. No pool figure was read.
- **No payment:** d6 is a periphery node with no relay here, so it cannot be paid by pointer from
  another node, and its wallet cannot pay (the `periphery` finding of S2.1); a payment from d5 would
  go to d6 only. **Not tried:** `dassie market-maker` against d6's IPC socket and a swap through d5.
  **Source** for what it would do: `spec/areas/rate-feed.md#market-maker`.

## Stopped

`kill -TERM` on `dev.pid`; no dev process remained.
