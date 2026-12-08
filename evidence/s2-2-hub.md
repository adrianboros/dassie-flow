# S2.2 run log: `hub`

One settlement hub on the fake XRP Ledger, four validators, two members, one payment between the
members. Labels: **source**, **inference**, **runtime observation** (this run).

**Revision.** Dassie `610efe75`, 8 Dec 2026, macOS, Node 26.13.0. Commands as in
[`../notes/running-the-dev-network.md`](../notes/running-the-dev-network.md); logs in
[`s2-2-logs/`](s2-2-logs/), screenshots in [`s2-2-screenshots/`](s2-2-screenshots/).

## Setup

- **Command (runtime observation):**
  `node --run dev -- --scenario hub --state-dir ~/dassie-dev/s2-2-hub --port-offset 20000 --no-proxy --headless`
  (a new state directory). Log: [`s2-2-logs/hub-run.log`](s2-2-logs/hub-run.log). It said
  "hub founds its hub on a new fake ledger, since its escrow stays on the old one: its nodes start
  from scratch" and "starting hub from scratch", then `info hub is running` about 40 s after the
  command (everything built already), but the hub was not ready then (below).
- **Scenario (source:** `apps/dev/src/scenario/scenarios.ts`, `hub`; `spec/areas/dev.md#scenarios`):**
  d1–d4 validate the hub, d1 is the sponsor and funds the escrow; d5 and d6 are the members and the
  bootstrap nodes, with the owner book of XRP and the hub's scheme `hub-xrpl-testnet-xrp`; the
  validators run no scheme to peer on.
- **Warnings at start (runtime observation):** d1–d4 logged at WARN "the hub's escrow is not set up
  as its rules say: no deposits are credited" before the hub was founded; the members' deposits
  went through afterwards. The same warning appeared in `cross-currency` (S2.1).
- **Ready (runtime observation):** `is running` was printed before the hub account existed. At that
  moment d5 `status` showed "no account yet, waiting for the first deposit to open it; 0 of 4
  validators answering" and 0 peers. About 60 s later both members had account 5 and 6, "4 of 4
  validators answering", and one peer each over `hub-xrpl-testnet-xrp`. **Inference:** wait about a
  minute after `is running` before a payment on a hub scenario.

## Before the payment (runtime observation, `dassie status` and `hub status`)

| | d5 | d6 |
|---|---|---|
| Node ID | `5pn3dttbieq2rzacyytbyw5wjvapmli7bq3elfa` | `eudgrduecmzhgkttqlivgnvsswtdkiyjsmhx3by` |
| Balance | 999.99997 XRP | 999.99997 XRP |
| Owner book (`xrpl-testnet-xrp+xrp`) | 898.99999 XRP | 898.99999 XRP |
| Hub ledger (`hub-xrpl-testnet-xrp+xrp`) | 97.79998 XRP | 97.79998 XRP |
| Hub account | 97.32498 XRP, 2 XRP reserve; 100 XRP deposited | 97.32498 XRP |
| Peer | d6: `hub-xrpl-testnet-xrp`, credit 0.475 XRP, nothing owed | d5, same |

Dashboard graph: d5 and d6 joined by one line, the four validators drawn alone
(`s2-2-screenshots/hub-dashboard.jpg`). The two node IDs are the same on every run of every
scenario at this pin (d5's ID here equals d5's in `two-hubs`): **runtime observation**, both runs.

## The payment

d5's wallet (`https://d5.localhost:25005/`) paid `$d6.localhost:25006`.

| Step | What the wallet showed (runtime observation) |
|---|---|
| Recipient | `d6 ($d6.localhost:25006)`, currency XRP |
| Review | you send XRP 2.0202; they receive XRP 2.0000; "Good for 5 more minutes" |
| After Send | **Sent**; you paid XRP 2.0000; 6:09:30 PM → 6:09:31 PM |

Screenshot: `s2-2-screenshots/hub-d5-payment-sent.jpg`. The review's 2.0202 is a ceiling, as in S2.1.

## What moved (runtime observation, status afterwards: [`s2-2-logs/hub-status-after.txt`](s2-2-logs/hub-status-after.txt))

| | Before | After |
|---|---|---|
| d5 hub ledger | 97.79998 XRP | 95.79995 XRP |
| d6 hub ledger | 97.79998 XRP | 99.7999 XRP |
| d5 ⇄ d6 peer line | nothing owed | d5: "the node owes 0.09375 XRP"; credit 0.38125 XRP |
| Owner books | 898.99999 each | unchanged |

- **Settlement was over the hub (runtime observation):** the hub ledger balances moved by the
  payment amount (d5 −2.00003, d6 +2.0000), the owner books did not move, and the peer lines show a
  small part owed on the credit (0.09375 XRP), the rest settled. d5's hub account was "in sync" and
  "4 of 4 validators answering" afterwards. **Source:** peers settle only over hubs
  (`spec/decisions/hubs-only.md`).
- **Inference:** the payment crossed one peering (d5 → d6), so there was no conversion; both
  nodes only booked XRP in the same hub.

## Restart starts from scratch (runtime observation)

Stopped with `kill -TERM $(cat <state>/dev.pid)` (printed `stopping…`, no dev process left), then
started again on the same, used state directory:
[`s2-2-logs/hub-restart.log`](s2-2-logs/hub-restart.log) printed the same two lines, "founds its hub
on a new fake ledger … start from scratch" and "starting hub from scratch". About a minute after
`is running`, d5 had its balances back at 999.99997 XRP, hub ledger 97.79998 XRP, nothing owed
([`hub-status-after-restart.txt`](s2-2-logs/hub-status-after-restart.txt)): the earlier payment was
gone. **Source** (`spec/areas/dev.md#scenarios`): a hub scenario's fake ledger is new on every run.

## Stopped

`kill -TERM` on `dev.pid` of each run; `stopping…` printed; no node, fake-ledger or dev-server
process remained (checked with `pgrep` and `ps`).
