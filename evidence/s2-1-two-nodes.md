# S2.1 run log: `two-nodes`

One payment between the two nodes of Dassie's `two-nodes` dev scenario, made from a node's wallet.

**Revision.** Dassie `610efe75` (the pin in `../README.md`), run on 8 Dec 2026 on macOS. Every
statement below is a **runtime observation** unless it says *source* or *inference*. Commands are
in [`../notes/running-the-dev-network.md`](../notes/running-the-dev-network.md); `<state>` is the
state directory given to `--state-dir`.

## Setup

- **Command (runtime observation):**
  `node --run dev -- --scenario two-nodes --state-dir <state> --port-offset 20000 --no-proxy --headless`
  from `dassie/`, Node 26.13.0 and pnpm 11.9.0. Ready when the log printed
  `info two-nodes is running` and `Dashboard: https://localhost:30100/`.
- **What the scenario is (source:** `apps/dev/src/scenario/scenarios.ts`, id `two-nodes`):** two
  nodes, both bootstrap nodes, both on the stub scheme with unlimited trust
  (`UNLIMITED_STUB`). Dassie's `spec/areas/dev.md#scenarios` says this scheme never settles.
- **Ports at offset 20000 (runtime observation):** d1 HTTP 24001, HTTPS and QUIC 25001, feed 26001;
  d2 24002 / 25002 / 26002; dashboard 30100; control channel 30101; rates server 30210.
- **Port 443 (runtime observation):** another program (Docker) was listening on `*:443`, so the SNI
  proxy was not used (`--no-proxy`) and pages were reached at their own ports.
- **Failed starts before this one (runtime observations).** With `--port-offset 1000`, d1's HTTP
  port became 5001 (4000 + 1 + 1000) and clashed with the HTTPS port of another dev environment
  already on this machine (`binding port 5001: Address already in use`). With `--port-offset 3000`,
  d2's HTTPS port 8002 was held by Docker. Both logs are kept outside the repository; the
  offset is added to *every* base (4000, 5000, 6000, 10100…), so two environments can overlap
  across bases.

## The payment

d2's wallet (`https://d2.localhost:25002/`) paid d1's payment pointer `$d1.localhost:25001`.

| Step | What the wallet showed (runtime observation) |
|---|---|
| Recipient | `d1 ($d1.localhost:25001)`, currency USD |
| Review | you send $1.51, they receive $1.50, "Good for 5 more minutes" |
| After Send | status **Sent**, "You paid $1.5000", started and finished 5:32:07 PM |
| d1 afterwards | balance $101.50 (was $100.00); recent: "Incoming payment, completed, $1.50" |
| d2 afterwards | ledger `stub+usd:equity/owner/local/pay` −$1.50 (its owner account, `equity/owner`, shows $100.00 on the debug page; the wallet balance of d2 was not re-read) |

The review's $1.51 is a quote ceiling; the payment sent was $1.5000 (runtime observation). Screenshots:
`s2-1-screenshots/two-nodes-d2-payment-sent.jpg`, `two-nodes-dashboard-before.jpg`,
`two-nodes-dashboard-after.jpg`.

## What the dashboard showed

- **Peerings (runtime observation).** The dashboard's graph drew d1 and d2 joined by one line.
  d2's *Nodes* debug page listed d1 as `peered`, "in the table as: bootstrap, member, registered,
  peer", distance 1; itself as "self, bootstrap, member". The log has `peered node=d2 scheme=stub
  inbound=true` on d1 and `inbound=false` on d2, then "settlement method confirmed" on both.
- **Traffic (runtime observation).** d2's *Packets* page showed the 1.50 payment as 15 packets
  of 100,000,000 units (the unit is 1e-9 of a dollar here: $0.10 each) from `local:1` to `peer:0`,
  all `fulfilled`, plus 5 `rejected T05`, and the sender's probes: `F08` rejections at
  757,575,759, 1,000,000,000 and 1,000,000,000,000 units and `F99` at 1,000,000, 1,000 and 1.
  The destination of every packet was `test.das.<d1's node ID>.stream-stub.<token>`.
- **Books (runtime observation).** d2's *Ledger* page: `stub+usd:assets/interledger/<d1>`
  $1,000,000,001.50, `stub+usd:contra/trust/<d1>` −$1,000,000,000.00 (the unlimited trust line),
  `stub+usd:assets/settlement` −$100.00, `equity/owner` $100.00, `equity/owner/local/pay`
  −$1.50. Fee, spread and loss accounts all $0.00.

## No settlement

**Runtime observation.** The scenario ran the stub with unlimited trust, so the 1.50 moved only
between the two nodes' own books as a debt on the peer account (d2 afterwards owes d1 by that
account) and no settlement took place: the scheme has none to make. Nothing in this run is
evidence of settlement (the plan for this session says so too). **Source:**
`spec/areas/dev.md#scenarios`, `spec/areas/settlement.md#the-stub-scheme`.

## Names and certificates seen (for the browser and wallet notes)

- **Runtime observation:** wallet pages at `https://dN.localhost:<5000+N+offset>/`; the dashboard
  at `https://localhost:<10100+offset>/`; payment pointers `$dN.localhost:<port>`.
- **Runtime observation:** the browser trusted every page without a warning, since the mkcert CA
  was already installed in the machine's trust store.
- **Runtime observation:** `<state>/tls/ca.pem` is byte-identical to `rootCA.pem` in the
  directory `mkcert -CAROOT` prints. Leaf certificates sit in `<state>/tls/`; `d1.localhost.pem`
  names `d1.localhost`, `localhost`, `127.0.0.1`; `localhost.pem` (the dashboard) names
  `localhost`, `dev-rpc.localhost`, `127.0.0.1`, `::1`; a third pair, `rates.pem`, serves the
  rates server. The details are in `../notes/running-the-dev-network.md`.

## Stopping

`kill -TERM $(cat <state>/dev.pid)` printed `stopping…` and left no node, Vite or ledger process
of this run (runtime observation).
