# S3.2 run log: the Phase 3 gate on the demo network

The demo scenario (`kidgarten-demo`, see [`../notes/demo-network.md`](../notes/demo-network.md))
applied to a clean checkout of Dassie at the pin, started from a new state directory, and one
payment sent along each path of the demo topology: parent → school (DSUSD), parent → association
(XRP), and XRP parent → DSUSD school (cross-asset). All three completed; so did a second DSUSD
parent's payment and a variant of the cross-asset payment. The route of every payment is recorded
from the nodes' packet traces, not inferred. Labels: **source**, **inference**, **runtime
observation** (this run).

**Revision.** Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with
[`../patches/demo-scenario.patch`](../patches/demo-scenario.patch), 8 Dec 2026, macOS, Node 26.
Logs in [`s3-2-logs/`](s3-2-logs/); home paths in them are shortened to `~`, the Dassie checkout to
`<dassie worktree>` and the scratch directory to `<scratch>`.

## The patch on a clean checkout (runtime observation)

- A new `git worktree` of Dassie, detached at `610efe75`, on a new local branch; `git am` of the
  patch applied without conflict (commit `4b54d3b2`). `git diff 042add3c HEAD` (the commit the patch
  was exported from) was empty: the tree is the one the patch was made from.
- `pnpm install --frozen-lockfile` and `node --run build:wasm` both exited 0 in that worktree; the
  dev server then built the node, the fake XRP Ledger, the wallet and the dashboard itself
  ([`s3-2-logs/run.log`](s3-2-logs/run.log)).

## Start (runtime observation, [`s3-2-logs/run.log`](s3-2-logs/run.log))

    node --run dev -- --scenario kidgarten-demo --state-dir ~/dassie-dev/s3-2-gate --port-offset 22000 --no-proxy --headless

- On a state directory that did not exist: `starting kidgarten-demo from scratch`, the front door
  `serving domain=kidgarten.localhost` with a new relay ID (`ut4udjbu…`, a new key, since the
  directory was new), then `info kidgarten-demo is running`. About 10 s later d5 showed `peers: 5`
  and both hubs `4 of 4 validators answering`.
- The same transient hub warnings as in S3.1 (escrow "not set up yet" / "not set up as its rules
  say"), and the same front-door warning `no bootstrap nodes: no names are served (set
  DASSIE_BOOTSTRAP_NODES)`, which S3.1's logs also show. The front door was **not** re-tested in
  this run (see *Not done*).
- Peerings as in S3.1 ([`s3-2-logs/status-after.txt`](s3-2-logs/status-after.txt)): d5 peers with
  d6, d8, d9 over `hub-xrpl-testnet-dsusd` and with d7, d10 over `hub-xrpl-testnet-xrp`; d6–d10
  each peer with d5 alone; d8, d9, d10 are periphery nodes with uplink d5 and relay `ut4udjbu…`
  connected.

## How payments were sent and routes recorded

- **Payments:** [`../harness/s2-1-stream-pay/stream_pay.ts`](../harness/s2-1-stream-pay/), over
  STREAM from a BTP token on the payer's node, paying from the named hub ledger. This session gave
  it an optional last argument, the payee's ledger for the incoming payment, and it now prints the
  incoming payment's ledger and received amount as the payee counts it.
- **Routes:** [`../harness/s3-2-routes/`](../harness/s3-2-routes/) reads every node's packet trace
  (`listPackets`) and joins one Prepare's records across nodes by its execution condition, which is
  the same on every hop (**source:** `proto/dassie/owner/v1/debug.proto`, `Packet.condition`). Each
  hop reads `node[from ledger-in -> to ledger-out]`; `btp:N` is a BTP client, `local:N` one of the
  node's own endpoints, here its STREAM receiver. `pay.sh` there wraps each payment: balances
  before and after, the payment, the routes over its time window.
- Amounts are in units of 10⁻⁹ of the asset (scale 9) unless written with a decimal point.

## The three paths (runtime observation)

| # | Path | Pays from → incoming payment on | Script | Payer | Payee | Log |
|---|---|---|---|---|---|---|
| 1 | Parent 1 d8 → school d6, 1 DSUSD | `hub-xrpl-testnet-dsusd+usd` → d6's default, `xrpl-testnet-xrp+xrp` | `sent 1000000000 of 1000000000` | DSUSD 99.99998 → 98.99996 | DSUSD 99.99998 → **100.99995**; XRP unchanged 999.99998; incoming payment **received 2.000000000 XRP** | [p1](s3-2-logs/p1-d8-d6.txt) |
| 2 | Parent 3 d10 → association d7, 1 XRP | `hub-xrpl-testnet-xrp+xrp` → d7's default, `hub-xrpl-testnet-xrp+xrp` | `sent 1000000000 of 1000000000` | XRP 999.99997 → 998.99995 | XRP 999.99997 → **1000.99995**; incoming payment received 1.000000000 XRP | [p2](s3-2-logs/p2-d10-d7.txt) |
| 3 | Parent 3 d10 → school d6, 1 XRP, **cross-asset** | `hub-xrpl-testnet-xrp+xrp` → `hub-xrpl-testnet-dsusd+usd` (named) | `sent 1000000000 of 1000000000` | XRP 998.99995 → 997.99994 | DSUSD 100.99995 → **101.44401583**; incoming payment received **0.444075830 USD** | [p3](s3-2-logs/p3-d10-d6-dsusd.txt) |

And two more:

| # | Path | Pays from → incoming payment on | Script | Payer | Payee | Log |
|---|---|---|---|---|---|---|
| 4 | Parent 2 d9 → school d6, 1 DSUSD | `hub-xrpl-testnet-dsusd+usd` → `hub-xrpl-testnet-dsusd+usd` (named) | `sent 1000000000 of 1000000000` | DSUSD 99.99998 → 98.99996 | DSUSD 101.44401583 → **102.44399583**; incoming payment received 1.000000000 USD | [p4](s3-2-logs/p4-d9-d6.txt) |
| 5 | Parent 3 d10 → school d6, 1 XRP, cross-asset to d6's **default** address | `hub-xrpl-testnet-xrp+xrp` → d6's default, `xrpl-testnet-xrp+xrp` | `sent 1000000000 of 1000000000` | XRP 997.99994 → 996.99992 | DSUSD 102.44399583 → **102.887750967**; XRP unchanged; incoming payment **received 0.887550274 XRP** | [p5](s3-2-logs/p5-d10-d6-default.txt) |

The payers lost a few hundred-thousandths more than they sent and the payees received a few less
than was delivered (for example d6 +0.99997 DSUSD for payment 1). **Not traced**; **inference:** the
fake XRP Ledger's fees on the hub settlements made during the payments.

## Routes (runtime observation, the fulfilled packets of each payment)

| # | Route | Packets | In at first hop → out at last hop |
|---|---|---|---|
| 1 | `d8[btp:0 hub-dsusd -> d5 hub-dsusd]  d5[d8 hub-dsusd -> d6 hub-dsusd]  d6[d5 hub-dsusd -> local:0 xrpl-testnet-xrp]` | 23 | 1 000 000 000 USD → 2 000 000 000 XRP |
| 2 | `d10[btp:0 hub-xrp -> d5 hub-xrp]  d5[d10 hub-xrp -> d7 hub-xrp]  d7[d5 hub-xrp -> local:3 hub-xrp]` | 13 | 1 000 000 000 XRP → 1 000 000 000 XRP |
| 3 | `d10[btp:1 hub-xrp -> d5 hub-xrp]  d5[d10 hub-xrp -> d6 hub-dsusd]  d6[d5 hub-dsusd -> local:6 hub-dsusd]` | 12 | 1 000 000 000 XRP → 444 075 830 USD |
| 4 | `d9[btp:0 hub-dsusd -> d5 hub-dsusd]  d5[d9 hub-dsusd -> d6 hub-dsusd]  d6[d5 hub-dsusd -> local:6 hub-dsusd]` | 14 | 1 000 000 000 USD → 1 000 000 000 USD |
| 5 | `d10[btp:2 hub-xrp -> d5 hub-xrp]  d5[d10 hub-xrp -> d6 hub-dsusd]  d6[d5 hub-dsusd -> local:0 xrpl-testnet-xrp]` | 13 | 1 000 000 000 XRP → 887 550 274 XRP |

(`hub-dsusd` is `hub-xrpl-testnet-dsusd+usd`, `hub-xrp` is `hub-xrpl-testnet-xrp+xrp`.)

- **Every payment went payer → Kidgarten node d5 → recipient**, the route the topology draws, over
  the hubs the topology draws: DSUSD parents and the school over the DSUSD hub, the XRP parent and
  the association over the XRP hub.
- **Where the conversion happens** (runtime observation, the per-hop amounts in the logs):
  - Payment 3 (and 5): **d5 converts** XRP → DSUSD between its two peers, as the topology says
    ("Kidgarten node · converts"); e.g. one packet 100 000 000 XRP in at d5, 44 420 944 USD out.
  - Payments 1 and 5: **d6 converts as well**, DSUSD → XRP at exactly 1 : 2, from its peer d5 into
    its own receiver on its XRP owner book (`local:0 xrpl-testnet-xrp+xrp`). This hop is not in the
    topology; it comes from which ledger d6's incoming payment is on (next section). With the
    incoming payment named on d6's DSUSD hub ledger (payments 3 and 4), d6 does not convert.
- **d5 charged nothing on same-asset forwarding** (100 000 000 in, 100 000 000 out, payments 2 and
  4): its peer settings read `connectorFeePpm: 0`, `fxSpreadPpm: 0`, `rebalancePpm: 50000`
  ([`s3-2-logs/status-after.txt`](s3-2-logs/status-after.txt)). **Source:** the fee and spread are
  owner settings, 0 unless set (`crates/dassie-connector/src/charges.rs`, `Charges`), and
  `DEFAULT_REBALANCE_PPM` is 50 000 (`crates/dassie-connector/src/pricing.rs`).
- Each payment also had rejected packets: a handful of one-unit or zero-amount packets that d6/d7
  rejected F99 or that the payer's node answered F08 itself, and one or two T04 at the payer or d5.
  **Inference:** STREAM's rate probing and exchange of limits, and in-flight limits on the peering;
  none stopped a payment. The full list is in each payment's log.

## Why d6's default address books on XRP while the money lands in DSUSD

The open item from S3.1. **Source** (Dassie `610efe75`):

- `createIncomingPayment` with no `ledger` uses the ledger of the node's default wallet address
  (`crates/dassie-node/src/rpc/payments.rs`, `create`). With no default chosen by the owner, that is
  the first of the node's wallet-address ledgers in sorted order, one per asset, a hub's ledger
  replacing the owner book of the same asset (`crates/dassie-node/src/open_payments/mod.rs`,
  `WalletAddresses::new`).
- d6 runs `xrpl-testnet-xrp` (an owner book, with no XRP hub), `xrpl-testnet-dsusd` and
  `hub-xrpl-testnet-dsusd`. Its wallet-address ledgers are therefore `xrpl-testnet-xrp+xrp` for XRP
  and `hub-xrpl-testnet-dsusd+usd` for DSUSD, and the default is the XRP one. **Runtime
  observation:** payments 1 and 5 got an address under `.stream-xrpl-testnet-xrp` and an incoming
  payment on `xrpl-testnet-xrp+xrp`; d7, whose XRP owner book is replaced by its XRP hub, got
  `.stream-hub-xrpl-testnet-xrp` (payment 2). This also matches S3.1's observation that
  `/.well-known/pay` (the default address) names XRP on d6.
- A packet from a peer into the node's own endpoints on another ledger converts "at spot,
  uncharged" (`spec/areas/connector.md`, *Amounts and conversion*), and each ledger's STREAM receiver credits the
  owner (`spec/areas/payments.md`, *Receiving*). The dev rates are "a dollar buys two XRP"
  (`apps/dev/src/rates.ts`, `DEV_RATES`).
- So (**runtime observation** of payment 1, explained by the source above): the DSUSD arrives from
  d5 on d6's DSUSD hub ledger, which is where d6's money is; d6's connector converts it at spot into
  its XRP receiver, which counts the incoming payment as 2 XRP; d6's XRP balance does not change and
  its DSUSD balance rises by the DSUSD that came. **Inference:** the XRP the receiver credits is
  matched by the owner's exchange accounts, which the owner's group holds
  (`spec/decisions/owner-ledger.md`), so the owner's XRP total is unchanged; not read from d6's
  journal.
- **Consequence for the demo (inference):** to have the school's incoming payment counted in DSUSD,
  name its DSUSD ledger: `createIncomingPayment { ledger: "hub-xrpl-testnet-dsusd+usd" }`, or
  `/pay/dsusd` over Open Payments (S3.1 saw that address answer USD), or set d6's default wallet
  address to DSUSD. Paying to the default address costs a cross-asset payer twice: payment 5
  converted XRP → DSUSD at d5 and DSUSD → XRP at d6, and the school's incoming payment shows 0.8876
  XRP for 0.4438 DSUSD received. The DSUSD parents' payment 1 converted once, at spot, and lost
  nothing to it.

## The rate on the cross-asset path

- **Runtime observation:** d5 converted at about 0.4441–0.4442 USD per XRP (payment 3: 444 075 830 out
  for 1 000 000 000 in), about 11% under the dev spot of 0.5 (**source:** `DEV_RATES`), with its
  fee and spread 0.
- **Source:** the curve converts a pair at spot × `w_in / w_out`, less the spread, each asset's
  weight `w = (1 − k) + k · target / share` against an equal target, the bonus for what the node
  lacks capped at `1 + k` and the penalty for taking it out uncapped (`spec/areas/connector.md`,
  *Inventory pricing*).
- **Inference:** d5 held about 996 XRP (≈ 498 USD at spot) and about 97 USD before payment 3, so a
  USD share of about 0.163; with `k` = 0.05 that gives `w_usd` ≈ 1.1035 and `w_xrp` ≈ 0.980, and a
  rate of 0.5 × 0.980 / 1.1035 ≈ 0.444 USD per XRP, the observed rate. The cross-asset payer pays
  for d5 being short of DSUSD, not a fee. The demo's scenario D5 (a non-zero fee) needs the fee set
  on d5; at the pin it is 0 by default.

## Stop (runtime observation)

`kill -TERM` on the dev server's `dev.pid`: `stopping…`; 20 s later no `dassie`, fake ledger,
front door or dev server process was left, and nothing listened on the run's ports.

## Not done

- **Front door:** not re-tested in this run (S3.1 tested it twice). Both S3.1's runs and this one
  logged `no bootstrap nodes: no names are served`, though S3.1's requests through the front door
  answered 200. **Not explained.**
- No payment over Open Payments, from a wallet page or through the front door; no settlement run to
  the hubs' floors or ceilings; d5's journal and exchange accounts were not read.
