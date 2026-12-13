# Running the dev network

The exact commands that started, reset and stopped Dassie's dev scenarios on one macOS machine
(Dassie `610efe75`, Node 26.13.0, pnpm 11.9.0, Rust 1.98.1). Written so a second person can
repeat the start from this page alone. Labels: **source** (Dassie `610efe75`, paths relative to
its repository), **runtime observation** (run logs in `../evidence/s2-1-*.md`), **inference**.

## Before you start

1. **Dassie at the pin, built.** `make pin rev=610efe75602a6b7e6ecbf0b3de6605c39c51a8c5`, then in
   `dassie/`: `pnpm install` and `node --run build:wasm`. **Runtime observation:** `node --run dev`
   did not work before `build:wasm` was run.
2. **Node 26 in every shell:** `. ~/.nvm/nvm.sh && nvm use 26 --silent` (**source:** `.nvmrc`; Dassie
   requires Node 26 and pnpm 11 at the pin).
3. **mkcert** is on the path and its CA is installed in the system trust store (`mkcert -install`,
   once), or the browser will warn. **Source:** `spec/areas/dev.md#certificates`. The first run
   makes the CA if there is none (`apps/dev/src/certs.ts`).
4. **Ports.** The environment needs, at offset 0: 443 for the SNI proxy; 10100 (dashboard), 10101
   (control), 10200 (fake XRP Ledger), 10210 (rates); and per node N: TCP 4000+N (HTTP), 5000+N
   (HTTPS, and UDP for QUIC), UDP 6000+N (rate feed) (**source:** `apps/dev/main.ts`,
   `apps/dev/src/scenario/node.ts`, `fake_ledger.ts`, `rates.ts`).
   **Runtime observation:** port 443 was taken by Docker here, and Dassie goes on without
   the proxy; the dashboard is then at `https://localhost:<10100+offset>/`.

## Start

From `dassie/` (pick a state directory outside any repository; it is created):

    . ~/.nvm/nvm.sh && nvm use 26 --silent
    STATE=$HOME/dassie-dev/two-nodes          # any new or reused directory
    node --run dev -- --scenario two-nodes --state-dir "$STATE" --port-offset 20000 --no-proxy --headless

Replace `two-nodes` with `periphery` or `cross-currency` (also `six-nodes`, `one-node`, and the
scenarios of S2.2). Run it in a terminal tab, or in the background with `> run.log 2>&1 &`.
**Ready** when the output ends with `info <scenario> is running` and
`Dashboard: https://localhost:30100/  <- Start here` (about 40 s for `two-nodes` and `periphery`
and about 90 s for `cross-currency`, with everything already built; **runtime observation**).

Flags (**source:** `apps/dev/main.ts`): `--scenario`, `--state-dir` (also `DASSIE_DEV_STATE_DIR`),
`--port-offset`, `--no-proxy`, `--headless` (no keys, no hints), `--no-watch`, `--dassie <binary>`.
`DASSIE_LOG=debug` in front of the command shows request-level node logs (default `warn`).

### Choosing the port offset

**Source:** the offset is added to every base port. **Runtime observation:** three things went
wrong with small offsets: offset 1000 made d1's HTTP port 5001, which another environment held
as its HTTPS port; offset 3000 made d2's HTTPS port 8002, which Docker held. The offset 20000
worked (HTTP 24001…, HTTPS 25001…, feed 26001…, dashboard 30100, control 30101, fake ledger 30200,
rates 30210) while another dev environment ran at offset 0. **Inference:** use an offset of 10000 or
more and check `lsof -nP -iTCP -sTCP:LISTEN` first. One state directory per scenario and per
environment; never the same directory twice (below).

## Use

- Dashboard: `https://localhost:30100/` (at offset 20000, no proxy). Its sidebar lists the nodes
  and "Open dN's wallet" links, which carry a login in the URL fragment (**source:**
  `spec/areas/dev.md#wallet-links`).
- Wallet of a node with a hostname: `https://dN.localhost:<25000+N>/`. Of a periphery node:
  `https://localhost:<25000+N>/`. Payment pointer: `$dN.localhost:<25000+N>` for a hostnamed
  node; `$<node ID>.dassiepay.net` for a periphery node (**runtime observation**, `s2-1-periphery.md`).
- Make a payment: payer's wallet → Send → recipient's pointer → amount → Review → Send
  (**runtime observation**, `s2-1-two-nodes.md`).
- A node's CLI: `DASSIE_DEV_STATE_DIR=$STATE node --run cli -- d2 status` (and `hub status`)
  (**source:** `apps/dev/cli.ts`).
- With the SNI proxy (port 443 free, no `--no-proxy`, offset 0) pages are at
  `https://localhost/` and `https://dN.localhost/` (**source:** `spec/areas/dev.md#sni-proxy`;
  **untested** here).

## Stop

    kill -TERM "$(cat "$STATE/dev.pid")"      # or Ctrl-C in the terminal that runs it

**Runtime observation:** it printed `stopping…`, and after 8–12 s no node, Vite or fake-ledger
process of that run was left. `dev.pid` holds the PID of `node apps/dev/main.ts`; the PID the shell
printed for a background `node --run dev` is a *wrapper*, and killing only that left the dev server
running. A second dev server on a state directory is refused (**source:** `spec/areas/dev.md#running-it`).
**Runtime observation:** a late-exiting old server removed the new one's `dev.pid` and `pids` files
from the same state directory, so wait for `stopping…` and the processes to go before reusing a state
directory.

## Reset

- **Wipe the state:** stop it, then `rm -rf "$STATE"`. The next start is from scratch.
- **By the tool (source:** `spec/areas/dev.md#restarts-and-resets`):** choosing another scenario, or
  starting with another `--scenario`, wipes the nodes' data; a plain restart keeps it, except for
  hub and live scenarios (`cross-currency` included), which start from scratch on every run
  (**runtime observation:** "starting cross-currency from scratch" on a fresh state directory;
  not tried on a used one).
- The CA is **not** per state directory (below), so a reset keeps it.

## Where the certificate authority is

- **Runtime observation:** the dev environment uses mkcert's default CA, the directory
  `mkcert -CAROOT` prints (on macOS `~/Library/Application Support/mkcert`: `rootCA.pem` and the key
  `rootCA-key.pem`). `<state>/tls/ca.pem` is a byte-identical copy of `rootCA.pem`, and the leaf
  certificates are in `<state>/tls/`. **Source:** `apps/dev/src/certs.ts` (`caFile`); a `CAROOT` of
  their own is passed only by the end-to-end tests.
- **Runtime observation:** leaf certificates, all issued by that CA: one per node
  (`dN.localhost.pem`, names `dN.localhost`, `localhost`, `127.0.0.1`), one for the dashboard
  (`localhost.pem`: `localhost`, `dev-rpc.localhost`, `127.0.0.1`, `::1`), one for the rates server.
  The nodes trust the CA through `DASSIE_EXTRA_CA_FILE` (**source:** `spec/areas/dev.md#certificates`).
- **Inference:** a browser or client that must open dev pages without a warning trusts
  `rootCA.pem`; the CA's key (`rootCA-key.pem`) must never be shared or committed.

## Which hostnames pages and wallets use

| What | Name and port (offset 20000) | Label |
|---|---|---|
| Dashboard | `https://localhost:30100/` (`https://localhost/` with the proxy) | runtime observation / source |
| Control channel | `localhost:30101`, `dev-rpc.localhost` is on its certificate | runtime observation (port) / source |
| Wallet of node N with a hostname | `https://dN.localhost:25000+N` | runtime observation |
| Wallet of a periphery node | `https://localhost:25000+N` | runtime observation |
| Open Payments pointer, hostnamed node | `$dN.localhost:25000+N` | runtime observation |
| Open Payments name, periphery node | `<node ID>.dassiepay.net`, no relay in dev | runtime observation |
| IPC sockets | `$XDG_RUNTIME_DIR` or `/tmp`, in `dassie-dev-<12 hex>/dN.sock` | runtime observation / source |

`*.localhost` resolves to loopback in browsers and in the nodes' resolver (**source:**
`spec/areas/dev.md#everything-stays-on-loopback`); a plain command-line client that does not map
`.localhost` needs `localhost` instead, which the nodes' certificates also name (the tests use
`localhost` for BTP, `tests/e2e/scenarios_test.ts`).

## Known traps

- **The simple scenarios settle nothing** (stub scheme, unlimited trust): never report settlement
  from `two-nodes`, `periphery`, `six-nodes`, `one-node` (**source:** `spec/areas/dev.md#scenarios`;
  **runtime observation:** `s2-1-two-nodes.md`).
- **A periphery node cannot pay from its wallet** without a reachable name: d1 answered 401 and
  contacted the public `dassiepay.net` host (`s2-1-periphery.md`). A core node can still pay it over
  STREAM (`../harness/s2-1-stream-pay/`). In `kidgarten-demo`, the fix is
  `../patches/periphery-main-name.patch` plus port 443 forwarded to the scenario's front door
  (`../evidence/s4-2b-periphery-names.md`; the forwarder is `../harness/dev-443-forwarder/`).
- **No front door in a plain scenario:** it is an option of a test (**source:** `spec/areas/dev.md`;
  `apps/dev/main.ts` has no flag for it). See "The front door" below.
- **`is running` does not mean the hub is ready** (hub scenarios): members join about a minute
  later. See "Hub scenarios" below.

## Hub scenarios (`hub`, `two-hubs`, `market-maker`)

Same start command as above with `--scenario hub` (or `two-hubs`, `market-maker`), a state
directory of its own and `--port-offset 20000 --no-proxy --headless`; evidence in
`../evidence/s2-2-hub.md`, `s2-2-two-hubs.md`, `s2-2-market-maker.md`.

- **Runtime observation:** `info <scenario> is running` came after about 40 s (`hub`), 2 minutes
  (`two-hubs`) and 90 s (`market-maker`), and the members' hub accounts and peerings appeared about
  a minute after that. Wait until `node --run cli -- dN status` shows `Hub … account …, in sync; 4 of
  4 validators answering` and a peer line before paying.
- **Runtime observation:** these scenarios start from scratch on every start, a restart on a used state
  directory too (`hub`: "founds its hub on a new fake ledger … start from scratch"; a payment made
  before the restart was gone afterwards). The hub-scenario logs say so at the top.
- Node numbers: `hub` d1–d4 validators (d1 sponsor), d5–d6 members; `two-hubs` d1–d4 validators,
  d5 XRP hub only, d6 and d7 both, d8 DSUSD hub only; `market-maker` d1–d4 validators, d5 core node,
  d6 periphery node pinned to d5 (**source:** `scenarios.ts`; **runtime observation**).
- Wallets of members with a hostname are at `https://dN.localhost:25000+N/` (links with the login on
  the dashboard); a periphery node's wallet is at `https://localhost:25000+N/`.
- A payment across the hubs is made in the sender's wallet to the pointer of a node in the other hub
  (`$d8.localhost:25008` from d5 in `two-hubs`). The nodes' debug pages (`/debug/packets`,
  `/debug/routing`, `/debug/ledger` under the node's wallet) show the packets and routes.
- `DASSIE_LOG=debug` in front of the command makes the log very large in `two-hubs` (the peer's
  per-request lines): about 850 KB in 2 minutes.

## The front door (through the end-to-end test)

There is no way to start a front door from the dev server (**source:** `ScenarioOptions.frontDoor`
is set only by tests). To observe one, from `dassie/`:

    . ~/.nvm/nvm.sh && nvm use 26 --silent
    node --run build:wallet && node --run build:e2e                       # once; minutes
    CHROME_BIN="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
      node --test --test-reporter=spec tests/e2e/front_door_test.ts       # passed in 8.4 s

The test needs `mkcert` and Chrome (not Pebble). Its ports are fixed (front door 18870, offset
14600), so do not run the dev scenarios at the same offsets at the same time. The test prints no
front-door log; `../harness/s2-2-front-door-log/` repeats its first step with the logs shown
(see `../evidence/s2-2-front-door.md`).

## The deterministic simulation (no dev environment needed)

See `../evidence/s2-1-simulation.md`: `cargo build --profile sim -p dassie-sim`, then
`target/sim/dassie-sim run node 12345` and `target/sim/dassie-sim explain node 12345`.

## The demo network, from clean (`kidgarten-demo` with a periphery payer)

The steps that started the demo network from nothing, with every patch, for the phase 4 gate
(**runtime observation**, `../evidence/s4-3-gate.md`). Offset 24000: nodes at 29001–29010, front
door at 34300, dashboard at 34100, harness at 4443.

1. **A Dassie worktree at the pin with the three patches**, in order (**runtime observation:**
   they applied cleanly on `610efe75`):

       git -C ../dassie worktree add --detach ../dassie-demo 610efe75602a6b7e6ecbf0b3de6605c39c51a8c5
       cd ../dassie-demo
       git am ../dassie-flow/patches/demo-scenario.patch \
              ../dassie-flow/patches/periphery-main-name.patch \
              ../dassie-flow/patches/front-door-consent-csp.patch

2. **Build** (Node 26 selected): `pnpm install --frozen-lockfile`, `node --run build:wasm`,
   `cargo build --bin dassie`, and the fake XRP Ledger:
   `cargo build --locked -p dassie-node --features testing --example fake_ledger`.
   - **Trap (runtime observation, source `apps/dev/main.ts`, `environment.ts`, `scenarios.ts`
     `unavailable`):** with `--dassie <binary>`, the dev server uses the fake ledger only if
     `target/debug/examples/fake_ledger` exists in the checkout. Without it, `kidgarten-demo` counts
     as unavailable and the server **silently starts `two-nodes` instead** (the log says
     `info starting two-nodes`). Check the first `starting` line.
   - The CLI (`node --run cli`) runs `target/debug/dassie` of the checkout; build it there, or copy
     the binary there.
3. **Port 443.** Check `lsof -nP -iTCP:443 -sTCP:LISTEN`. It must be free for the forwarder. The
   forwarder is needed for owner-RPC payments from a parent too, not only for the harness: without
   it d7 answered d10's payment with "the other wallet refused, with 401", and with it the same
   payment passed (**runtime observation**, `../evidence/s5-4-gate.md`, network C). **Inference:**
   the receiving node fetches the payer's keys under the front door's name
   (`../evidence/s5-3-d7.md`). On the
   machine of these runs another project's Docker container has held it before; stopping it is that
   project's owner's call, not this runbook's.
4. **Start**, in this order, each in its own terminal or in the background:

       STATE=$HOME/dassie-dev/demo-$(date +%s)        # a new directory: a clean start
       node --run dev -- --scenario kidgarten-demo --state-dir "$STATE" \
         --port-offset 24000 --no-proxy --headless --no-watch --dassie target/debug/dassie
       node ../dassie-flow/harness/dev-443-forwarder/forward-443.ts . 34300

   Ready when the log says `info starting kidgarten-demo from scratch`, then
   `info kidgarten-demo is running` (about 60 s here), and `node --run cli -- d10 status` shows
   `…kidgarten.localhost/` **first**, `Relay … connected` and the hub `in sync; 4 of 4 validators
   answering`.
   **Before a parent's first payment**, also wait until the parent's routes reach the payee:
   right after the checks above, d10's first quote to the school failed with 502 "there is no
   route to the receiver", and nine seconds later it passed (**runtime observation**,
   `../evidence/s5-1-d4-balanced.md`, D4-R). The owner RPC's `listRoutes` on the parent's node
   lists the payee's node ID once it is there. The harness shows the error and offers *Ask my
   wallet again*.
5. **The harness**, from `harness/orchestrator` (its README): `ORCH_DEMO=1 ORCH_STATE=<dir with
   client-ed25519.pem, cert.pem, key.pem> ORCH_OFFSET=24000 ORCH_TODAY=2026-12-17 mix phx.server`,
   without `ORCH_FRONT_DOOR_PORT`, so its front door traffic goes through 443 as the nodes' and
   Safari's does.
6. **The Simulator** trusts the dev CA: `xcrun simctl keychain <udid> add-root-cert
   "$(mkcert -CAROOT)/rootCA.pem"`. Open `https://localhost:4443/`.

**Stop:** `kill -TERM "$(cat "$STATE/dev.pid")"`, stop the forwarder and the harness, then check
`pgrep -fl 'dassie|fake_ledger|main.ts'` prints nothing of this run.
