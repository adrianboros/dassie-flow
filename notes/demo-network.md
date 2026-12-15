# The demo network (`kidgarten-demo`)

A dev scenario of Dassie's that builds the demo's network on one machine: a Kidgarten core node in
an XRP hub and a DSUSD hub, a school node, an association node, three parents' periphery nodes
pinned to the Kidgarten node and named under a front door, and four hub validators. It is added to
Dassie by [`../patches/demo-scenario.patch`](../patches/demo-scenario.patch). Everything in it is
synthetic: dev keys from Dassie's public vanity table, test XRP and test DSUSD on Dassie's fake XRP
Ledger, no real money.

Labels: **source** (Dassie `610efe75` with the patch applied, paths relative to Dassie's
repository), **inference**, **runtime observation** (run logs in
[`../evidence/s3-1-demo-scenario.md`](../evidence/s3-1-demo-scenario.md)).

## The patch

- **Applies to** Dassie commit `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` (the pin in
  `../README.md`). Made with `git format-patch` from a local branch; `git apply --check` passed on a
  clean checkout of that commit (**runtime observation**).
- **Apply:** in `dassie/`, `git switch -c demo-scenario 610efe75 && git am ../dassie-flow/patches/demo-scenario.patch`
  (or `git apply` to leave it uncommitted).
- **What it changes (source, the patch):** `apps/dev/src/scenario/scenarios.ts` gains the scenario
  `kidgarten-demo`, an optional `frontDoor` field on a scenario definition and the constant
  `FRONT_DOOR_PORT` (10300); a scenario with a front door and no periphery node is refused.
  `apps/dev/src/scenario/mod.ts` starts the scenario's own front door when the caller passes none.
  A scenario's `mint` gains an optional `byNode`, what some nodes are minted instead of its
  `value`, checked like the rest of the definition (an index that is no node, or a node without
  the token's scheme, is refused); `kidgarten-demo` mints d5 500 DSUSD and the other DSUSD nodes 100.
  `apps/dev/src/scenario/scenarios_test.ts` gains one test of the scenario's shape and its mint.
  Nothing in the node, the wallet or the dashboard changes.
- **Checks (runtime observation):** `node --test apps/dev/src/scenario/scenarios_test.ts
  apps/dev/src/scenario/hubs_test.ts` passed (all tests, the new one included); `tsc -p apps/dev`,
  `dprint check` and `oxlint` on the changed files were clean. Again after `mint.byNode` was added
  (12 Dec): 20 tests passed, `tsc -p apps/dev`, `dprint check` and `oxlint` clean, and the other two
  patches still applied on top with `git am`.

## Nodes

Node names, ports and IDs are fixed by the node's slot (**source:** `apps/dev/src/scenario/node.ts`,
`apps/dev/src/vanity.ts`; **runtime observation:** the same IDs in both runs and in the S2.2 runs).
Ports below are at port offset 21000; at offset 0 subtract 21000.

| Node | Role in the demo | Dassie role | Schemes (source) | Hubs | Node ID (runtime observation) |
|---|---|---|---|---|---|
| d1 | validator, **sponsor of both hubs** | core, no peers | `xrpl-testnet-xrp` | validates both | `4lhg2yuwje6ai2ly6suw42foizfxpkbrigaowiy` |
| d2 | validator | core, no peers | none | validates both | `flk53ojegpu3gomxs7iuakthij45fwlowlswjcy` |
| d3 | validator | core, no peers | none | validates both | `2qxsr6l3n4amomoghf3fvv5tlxp3fuid5xeyjby` |
| d4 | validator | core, no peers | none | validates both | `tq3yod5kmtjrjm7fhvmaxax2iusvzswescizfkq` |
| **d5** | **Kidgarten node**: holds XRP and DSUSD, converts | core, the only bootstrap node, dev core node | `xrpl-testnet-xrp`, `hub-xrpl-testnet-xrp`, `xrpl-testnet-dsusd`, `hub-xrpl-testnet-dsusd` | XRP and DSUSD | `5pn3dttbieq2rzacyytbyw5wjvapmli7bq3elfa` |
| d6 | **school**, receives DSUSD | core, dev core node | `xrpl-testnet-xrp`, `xrpl-testnet-dsusd`, `hub-xrpl-testnet-dsusd` | DSUSD | `eudgrduecmzhgkttqlivgnvsswtdkiyjsmhx3by` |
| d7 | **association**, receives XRP | core, dev core node | `xrpl-testnet-xrp`, `hub-xrpl-testnet-xrp` | XRP | `2wubso2ncw5at2mf5ps73sbz5mqhri2ho3phm3y` |
| d8 | **Parent 1**, pays DSUSD | periphery, uplink d5, front door relay | as d6 | DSUSD | `w6rppvwe3kugbrfl5elr4slxxev2jwktcr7dgxq` |
| d9 | **Parent 2**, pays DSUSD | periphery, uplink d5, front door relay | as d6 | DSUSD | `zlaagg2u2mhmngotmg6z5ojl7c2mkxzcxu7to2a` |
| d10 | **Parent 3**, pays XRP | periphery, uplink d5, front door relay | as d7 | XRP | `uq3bwexkvghmmwsvwi5rc72cdf62hw3zczt5fmi` |

- **Hub sponsor (source and runtime observation):** d1 sponsors both hubs. The scenario names it
  (`sponsor: 0` in both hubs), and at runtime d1's `listHubFoundings` listed two foundings, both at
  stage `FOUNDED`, while d2 and d5 listed none. d1 funds each escrow from its owner book of XRP
  (**source:** `spec/areas/hubs.md#founding-a-hub`). The Kidgarten node is **not** a sponsor or a
  validator; it is a member of both hubs.
- **Dev core nodes (source):** `DASSIE_DEV_CORE_NODES` is set by the scenario code
  (`Scenario.#devCoreNodes`, `mod.ts`) to every node that is not a periphery node, so d5 is named
  core from its start, without the hour promotion takes (`spec/decisions/promotion-to-core.md`); so
  are d1–d4, d6 and d7. The patch adds nothing for this: Dassie's scenario code already does it.
  **Runtime observation:** d5, d6, d7 reported "a member of the network, in its core".
- **Assets (source, `mint` and the faucet):** every node's XRP Ledger account starts with 1000
  test XRP from the fake ledger's faucet; every node that runs `xrpl-testnet-dsusd` (d6, d8, d9) is
  minted 100 test DSUSD, and **d5 500**, so its DSUSD is worth its 1,000 XRP at the dev rate (2 XRP
  a dollar) and its conversions start at spot (**runtime observation:** d5 "499.99996 DSUSD", 400
  of it on its owner book, `../evidence/s5-1-logs/patched-mint-status.txt`; why:
  `../evidence/s5-1-d4.md` and `s5-1-d4-balanced.md`). Each member funds about 100 of each hub's
  asset into its hub account
  from its own owner book (**runtime observation:** "100 XRP deposited", "100 DSUSD deposited" on d5).
- **Peerings (runtime observation, both runs):** d5 peers with d6 and d8, d9 over the DSUSD hub and
  with d7 and d10 over the XRP hub (5 peers); d6, d7, d8, d9, d10 each peer with d5 alone; the
  validators peer with nobody. This is the topology as drawn: the parents' uplink is the Kidgarten
  node, the school and association reach the parents only through it.

## Wallet addresses

Open Payments wallet addresses, one per asset, at `/pay/<asset>` (**source:**
`spec/areas/payments.md`, "One wallet address per asset"). At offset 21000:

| Node | Wallet (owner's page) | Wallet addresses | Label |
|---|---|---|---|
| d5 Kidgarten | `https://d5.localhost:26005/` | `https://d5.localhost:26005/pay/xrp`, `…/pay/dsusd` | runtime observation (both 200) |
| d6 school | `https://d6.localhost:26006/` | `https://d6.localhost:26006/pay/dsusd` (USD, scale 9), `…/pay/xrp` | runtime observation (both 200) |
| d7 association | `https://d7.localhost:26007/` | `https://d7.localhost:26007/pay/xrp` (`/pay/dsusd` is 404) | runtime observation |
| d8 Parent 1 | `https://localhost:26008/` | `https://w6rppvwe3kugbrfl5elr4slxxev2jwktcr7dgxq.kidgarten.localhost/pay/xrp` | runtime observation (200 through the front door) |
| d9 Parent 2 | `https://localhost:26009/` | `https://zlaagg2u2mhmngotmg6z5ojl7c2mkxzcxu7to2a.kidgarten.localhost/pay/…` | runtime observation (`/.well-known/pay` 200) |
| d10 Parent 3 | `https://localhost:26010/` | `https://uq3bwexkvghmmwsvwi5rc72cdf62hw3zczt5fmi.kidgarten.localhost/pay/xrp` | runtime observation (`/.well-known/pay` 200) |

- `/.well-known/pay` answered on every node with `assetCode` **XRP**, also on the school node,
  whose money is DSUSD (**runtime observation**). **Inference:** a client should use `/pay/dsusd`
  for the school and the DSUSD parents, never the bare `/.well-known/pay`.
- `/pay/usd` is 404 everywhere: the DSUSD address is named `dsusd` (**runtime observation**).
- A periphery node also keeps its default name `<node ID>.dassiepay.net` (its `status` lists both),
  which reaches nothing of ours in a dev run (**runtime observation**; see
  `../evidence/s2-1-periphery.md`). Use the `kidgarten.localhost` name.
- `/pay/dsusd` on d8 answers through the front door, signed by d8 (**runtime observation**, two
  runs, `../evidence/s7-2-run-through.md`). **Runtime observation (15 Dec probe,
  `../evidence/s15dec-periphery-collector.md`):** the same address resolves on d9, and both d9's and
  d8's `/pay/dsusd` accepted an incoming payment from an outside client and received 1 USD from
  the other parent; d10's `/pay/xrp` received 1.999950973 XRP for 1 USD sent from d9.

## The front door, and how it is wired

A front door is not a scenario at Dassie's pin: it is an option the code that starts a scenario
passes (`ScenarioOptions.frontDoor`), and the dev server passes none (**source:** `mod.ts`,
`environment.ts`). The patch wires it in **from the scenario definition**: `kidgarten-demo` says
`frontDoor: { domain: "kidgarten.localhost" }`, and `Scenario.start` starts that front door when the
caller passed no `frontDoor` of its own, on `127.0.0.1` at `FRONT_DOOR_PORT` (10300) plus the port
offset; a test that passes one still wins (**source:** the patch). Everything after that is Dassie's
own code: the front door starts before the nodes, and each periphery node gets
`DASSIE_RELAY` (the front door) and `DASSIE_PUBLIC_NAMES` = `<node ID>.kidgarten.localhost`.

- **Runtime observation:** the front door logged `front door serving domain=kidgarten.localhost`;
  d8, d9, d10 each reported `Relay hmmdxbxz… at https://localhost:31300, connected`.
- **Its names are on the default port** (**source:** `apps/dev/src/front_door.ts`). A client
  connects to `127.0.0.1:<10300+offset>` but asks for the name without a port: with
  `--resolve name:31300:…` and the port in the URL the front door answered **421** "this front door
  does not serve that name"; with the URL on port 443 and the connection redirected it answered 200
  (**runtime observation**). With curl:

      curl --cacert "$STATE/tls/ca.pem" \
        --connect-to <node ID>.kidgarten.localhost:443:127.0.0.1:31300 \
        https://<node ID>.kidgarten.localhost/.well-known/pay

  A label that is no node answers 404 (**runtime observation**).
- The front door's key stays in `<state>/front-door/` and was the same in both runs (relay ID
  `hmmdxbxz…`; **runtime observation**), while the nodes started from scratch.
- **Inference:** a browser cannot open these names without a proxy that maps them, as Dassie's
  front-door end-to-end test does for Chrome (`tests/e2e/front_door_test.ts`).
- **A parent cannot pay over Open Payments with this patch alone.** A periphery node signs as a
  client by its main name, which at the pin is always `<node ID>.dassiepay.net` (**source:**
  `Names::new`, `crates/dassie-node/src/open_payments/mod.rs`). The receiving node then looks for
  its keys on the public internet and answers 401 (**runtime observation**,
  `../evidence/s4-2b-periphery-names.md`). With
  [`../patches/periphery-main-name.patch`](../patches/periphery-main-name.patch) applied on top of
  this one, and port 443 forwarded to the front door, the parents' quotes pass and a parent's
  payment ran to `paid` from Safari (same evidence).

## Start

Prerequisites as in [`running-the-dev-network.md`](running-the-dev-network.md) (Dassie at the pin,
built, `mkcert`, Node 26). Apply the patch, then from `dassie/`:

    . ~/.nvm/nvm.sh && nvm use 26 --silent
    STATE=$HOME/dassie-dev/kidgarten-demo
    node --run dev -- --scenario kidgarten-demo --state-dir "$STATE" --port-offset 21000 --no-proxy --headless

- **Runtime observation:** `info kidgarten-demo is running` and the dashboard line came about
  2 minutes after the command; the members' hub accounts and all five peerings of d5 were there
  about 75 s later. Wait until `DASSIE_DEV_STATE_DIR=$STATE node --run cli -- d5 status` shows two
  `Hub … 4 of 4 validators answering` lines and `peers: 5` before paying.
- The offset 21000 puts the dashboard at `https://localhost:31100/`, the fake ledger at 31200,
  rates at 31210, the front door at 31300, node N's HTTPS at `26000+N` (**source:** base ports in
  `apps/dev`; **runtime observation:** no clash on this machine). Check
  `lsof -nP -iTCP -sTCP:LISTEN` first.

## Pay (what was tested)

Over STREAM from a parent's node, with the script in
[`../harness/s2-1-stream-pay/`](../harness/s2-1-stream-pay/) (set up as its README says), naming the
hub ledger the payer pays from:

    node stream_pay.ts "$STATE" d8 d6 1000000000 hub-xrpl-testnet-dsusd+usd   # Parent 1 → school, 1 DSUSD
    node stream_pay.ts "$STATE" d10 d7 1000000000 hub-xrpl-testnet-xrp+xrp    # Parent 3 → association, 1 XRP

Both completed in both runs (**runtime observation**). The S3.2 gate added the cross-asset path
(d10 → d6) and Parent 2, and recorded each route from the packet traces
([`../evidence/s3-2-gate.md`](../evidence/s3-2-gate.md)). Without a sixth argument the school's
incoming payment is on its default address, which books on its XRP owner book, so d6 converts the
DSUSD it gets into XRP at spot and counts the payment in XRP (**source and runtime observation**,
there); to receive in DSUSD, name the ledger:

    node stream_pay.ts "$STATE" d10 d6 1000000000 hub-xrpl-testnet-xrp+xrp hub-xrpl-testnet-dsusd+usd  # XRP → school's DSUSD

The hubs' foundings can be listed with
[`../harness/s3-1-hub-foundings/`](../harness/s3-1-hub-foundings/).

## Stop and reset

- **Stop:** `kill -TERM "$(cat "$STATE/dev.pid")"`; it printed `stopping…` and after 15 s no node,
  fake ledger or front-door process was left (**runtime observation**).
- **Reset:** none needed. A hub scenario starts from scratch on every start, a restart on the same
  state directory included (**source:** `startsFresh`, `scenarios.ts`; **runtime observation:** run 2
  on run 1's directory logged "starting kidgarten-demo from scratch", and the balances were back to
  their starting values). `rm -rf "$STATE"` removes the front door's key too.

## Where it differs from the drawn topology

- **Built as drawn:** the Kidgarten node in both hubs, the school in the DSUSD hub, the association
  in the XRP hub, three parents pinned to the Kidgarten node, four validators, a front door for the
  parents (**runtime observation**, peerings above).
- **The parents are hub members, not only uplinked nodes** (**source:** `invalidHubs`, `hubs.ts`):
  at the pin a scenario with hubs lets a member run only its hubs' schemes and owner books, and no
  other node may run a hub's scheme. So a parent cannot peer with the Kidgarten node over anything
  but a hub; Parents 1 and 2 are DSUSD hub members and Parent 3 an XRP hub member, each settling
  with the Kidgarten node over that hub.
- **The sponsor is validator d1, not the Kidgarten node** (choice of this session, following
  `two-hubs`). Making d5 the sponsor would also pass the scenario's checks (**source:** only the XRP
  owner book is required of a sponsor); it was not tried.
- **Join order (source:** `mod.ts`, `#foundHubs`): members of more hubs join first: d5 alone, then
  d6–d10. So d5 is every other member's only candidate when they look for peers, which is what the
  trap about members of both hubs asks for.
