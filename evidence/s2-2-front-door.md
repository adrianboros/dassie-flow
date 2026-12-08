# S2.2 run log: the front door, through the end-to-end test

A front door is not a scenario that can be chosen: it is an option a test passes to
`Scenario.temporary` (`ScenarioOptions.frontDoor`, **source:** `apps/dev/src/scenario/mod.ts`, `apps/dev/main.ts`
has no flag for it). So it was observed through Dassie's own test, and through a small script that
repeats the test's first step with the logs switched on. Labels: **source**, **inference**,
**runtime observation**.

**Revision.** Dassie `610efe75`, 8 Dec 2026, macOS, Node 26.13.0. Logs in
[`s2-2-logs/`](s2-2-logs/) (`front-door-*`).

## What had to exist first (runtime observation)

- The test reads the binary `dassie/target/e2e/dassie` and `target/e2e/examples/fake_ledger`; the
  dev environment's builds are elsewhere. They came from `node --run build:wallet && node --run
  build:e2e` in `dassie/` (the Rust build had not been done at this pin: a few minutes in the background; **source:**
  `package.json` `build:e2e`). `mkcert` was on the path; the test needs it (`missingScenarioTools`).
- Chrome: the test finds it by `CHROME_BIN`, or `google-chrome`, `chromium` on the path
  (`tests/e2e/harness.ts`, **source**). On macOS the app's binary was passed:
  `CHROME_BIN="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"`. Pebble and
  `systemd-socket-activate` are not needed by this test file (only by the install tests).
- The test's ports: front door **18870** (TCP and UDP), scenario offset 14,600 (nodes at 18601+, …);
  all fixed in `harness.ts` (**source**).

## The test (runtime observation)

    cd dassie && . ~/.nvm/nvm.sh && nvm use 26 --silent
    CHROME_BIN=… node --test --test-reporter=spec tests/e2e/front_door_test.ts

[`s2-2-logs/front-door-test.log`](s2-2-logs/front-door-test.log): `✔ an app spends from a node
without a hostname, with consent in its wallet (8449 ms)`, 1 test, 1 pass, 0 failures. The test
prints nothing else, and does not pass `onLine` to the scenario, so **no front-door log is produced
by the test itself** (**source**: `front_door_test.ts`, no `onLine`; `scenario/mod.ts` forwards the
front door's lines only through it).

## How a client reaches a periphery node (source: the test; runtime observation: it passed)

1. `Scenario.temporary("periphery", { frontDoor: { domain: "front-door.test", port: 18870 } })`:
   the scenario starts a front door first (`dassie front-door` on `127.0.0.1:18870`, certificate
   for `*.front-door.test` under the scenario's CA), then the nodes. The periphery node (**d2**)
   keeps the front door as its relay (`DASSIE_RELAY` set to the entry the front door printed) and
   answers at **`<node ID>.front-door.test`**; the core node d1 is its uplink.
2. **No resolver knows `front-door.test`.** The client maps every name under it to
   `127.0.0.1:18870`: the test sets undici's global dispatcher to a connector that rewrites the
   target host and port but keeps the TLS server name (`throughFrontDoor`), and gives Chrome a local
   `CONNECT` proxy that does the same (`frontDoorProxy`). A real front door's names are on port 443
   and in DNS.
3. The test waits until `GET https://<node ID>.front-door.test/.well-known/pay` is 200, checks that
   the wallet address's `id` is that URL and its `authServer` is `https://<name>/gnap`, then, through
   the front door, creates an incoming payment, requests an outgoing-payment grant (pending; the
   `interact.redirect` is `https://<name>/gnap/interact/…`), shows the front door's page "Approve
   this in your Dassie app" in Chrome, approves in the node's own wallet on
   `https://localhost:<node's HTTPS port>`, continues the grant, quotes, and pays 0.25 units of USD
   (250,000,000 at scale 9); the incoming payment ends `completed`. All of it passed.

## The front-door log and the name (runtime observation)

[`front_door_log.ts`](../harness/s2-2-front-door-log/front_door_log.ts) starts the same scenario on the
same ports with `onLine` set and `DASSIE_LOG=debug`, asks for the node's name, and prints the
lines of the front door and the relay lines of the node:
[`s2-2-logs/front-door-log.txt`](s2-2-logs/front-door-log.txt). It exited 0.

- **The name the periphery node answered to:** `flk53ojegpu3gomxs7iuakthij45fwlowlswjcy.front-door.test`,
  where `flk53oje…` is the periphery node's ID (d2). `GET https://<that name>/.well-known/pay` returned
  **200** and a wallet address whose `id` was `https://flk53oje….front-door.test/.well-known/pay`, `publicName`
  `d2`, `authServer` `…/gnap`, `assetCode` USD, scale 9. (This is the node's own answer; it names
  itself by the name it was reached at.)
- **What the front door's own log shows:**

      [front-door]  INFO  dassie::front_door: front door serving domain=front-door.test
      [front-door]  INFO  dassie::front_door: nodes name this front door as their relay with DASSIE_RELAY='{"id":"m4rbwbtoy…","publicKey":…,"url":"https://localhost:18870"}'
      [front-door]  WARN  dassie::front_door: no bootstrap nodes: no names are served (set DASSIE_BOOTSTRAP_NODES)
      [front-door] DEBUG  dassie::front_door: no answer from the node node=flk53ojegpu3gomxs7iuakthij45fwlowlswjcy missed=NotConnected   (×4, before the node connected)

  The front door's log names the node **by its ID** (`node=flk53oje…`), and it does not print the
  host a client asked for or the answer's name. The ID is the label of the name. The WARN is the
  dev setting: the front door reads no registrars (`DASSIE_BOOTSTRAP_NODES=[]`), so only
  `<node ID>.front-door.test` names are served, none of a node's chosen names (**source:**
  `spec/areas/http.md#front-doors`, `front_door.ts` header).
- **The node's side:** `[d2] INFO dassie::peer: connected to the chosen relay relay=m4rbwbtoy…`, then
  `[d2] DEBUG dassie::http: serving a relayed stream client=m4rbwbto… relay=127.0.0.1:18870`.
  `NotConnected` from the front door ended once d2 had connected to its relay, after which the
  request was answered 200.
- **A label that is no node:** `GET https://nosuchnode.front-door.test/.well-known/pay` → **404**
  (**source:** `spec/areas/http.md#front-doors`: a label that is no node's is 404).
- **The node ID is fixed per scenario slot (runtime observation):** `flk53oje…` is also the ID of
  `d2` in the `two-hubs` run, and `4lhg2yuw…` (the core node here) that of `d1` there. **Inference:**
  IDs derive from the node's slot in the scenario, not from the run.

## For S3.1 (inference)

A scenario started from the dev server has no front door; `apps/dev/main.ts` has no option for one.
To use one, the code that builds the scenario has to pass `frontDoor`, and the client must map the
domain to the front door's loopback port itself (no resolver, port ≠ 443), as the test does. Also
note a periphery node's wallet pays nobody without a reachable name (S2.1); under a front door the
test used an outside Open Payments client instead, not the periphery wallet. Whether the periphery
wallet pays through a front door was **not tried**.

## Stopped

The test and the script stop their scenario and front door themselves. A check afterwards found
no `dassie`, `fake_ledger`, front-door or dev-server process of ours, and nothing listening on
18870 or 30100; the Chrome the test had started was gone a few seconds after the test.
