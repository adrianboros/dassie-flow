# S4.2b — Why a periphery payer got 401, and what makes it pay

Date: 2026-12-12 · Dassie revision: `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with the
`kidgarten-demo` patch (commit `4b54d3b2`), and for run 2 also
[`../patches/periphery-main-name.patch`](../patches/periphery-main-name.patch) · Harness:
`harness/orchestrator` as of S4.2, unchanged · Device: iPhone 17 simulator, iOS 27.2, Safari.

Labels: *source* (Dassie at the revision above, paths relative to its repository), *inference*,
*runtime observation* (this session's runs; excerpts in [`s4-2b-logs/`](s4-2b-logs/), screenshots
in [`s4-2b-screenshots/`](s4-2b-screenshots/)). Request and response lines are redacted: tokens,
signatures, nonces, interaction keys, hashes and STREAM secrets are `<redacted>`.

## Verdict

| Question | Answer |
|---|---|
| Why did `quote.create` at the periphery node d10 return 400 "the other wallet refused, with 401"? | d10 names itself as a client by its **main name**, which for a node without a hostname is always `<node ID>.dassiepay.net`. The receiving node d7 checks d10's grant request by fetching d10's key set there, on the public internet. The public `dassiepay.net` front door answers 503 because d10 is not connected to it. d7 then refuses the grant with 401. |
| Was the earlier `dassiepay.net` inference right? | **Yes.** This run confirms it: the public connection starts 30 ms after d10's request reaches d7, and the 400 comes back 1 ms after it ends. |
| Is it autopeering or registrar lookups? | **No.** In 5 min 17 s of the network running with no payment, during peering, hub joining and name-list polling, no node connected to any non-loopback address. In the whole run, `dassiepay.net` appears once, during the one payment attempt. |
| Smallest fix without mocking | Make the front door name the main one: a dev-build-only switch (`DASSIE_DEV_MAIN_PUBLIC_NAME=1`; 120 lines added, 9 changed, tests included), set by the scenario for the periphery nodes, plus port 443 forwarded to the front door. At the pin, no setting does this. |
| Can the two-tab periphery flow in `harness/orchestrator` run to payment? | **Yes**, with the patch and the 443 forwarder. It ran from Safari on the simulator and was paid (10.00 XRP, d10 → d7). A second payment (20.00 XRP) also completed. In Safari at the pin, the front door's waiting page never moves on by itself: Safari's Content Security Policy check blocks its status requests (confirmed in Web Inspector's console). With a second small patch, [`front-door-consent-csp.patch`](../patches/front-door-consent-csp.patch), it does, and run 5 went from approval to **paid** with no manual step ([below](#the-waiting-page-in-safari)). |
| Deploy online instead? | Not to fix this: a real domain changes nothing by itself (below). Keep the local network for the demo; see [the recommendation](#should-the-demo-run-online-on-a-real-domain). |

## What Dassie says (source)

- **The main name.** `spec/areas/payments.md#the-nodes-names`: a node without a hostname answers
  first to `<node ID>.dassiepay.net`, then to the names its owner adds, then to the names it holds.
  "The first name is the main one: the node's name to its owner, and as a client of other wallets."
  In code, `Names::new` (`crates/dassie-node/src/open_payments/mod.rs`) always puts
  `default_name(id)`, built from `DEFAULT_FRONT_DOOR_DOMAIN = "dassiepay.net"`, first. The doc
  comment says "The default front door name stays the main one whatever the node holds".
  `Names::main()` takes the first origin.
- **Added names never become the main one.** `DASSIE_PUBLIC_NAMES` (`env.rs`, `public_names`) adds
  names after the default one. The scenario sets it to `<node ID>.kidgarten.localhost` for d8–d10
  (`apps/dev/src/scenario/mod.ts`), so those nodes *answer* at the run's front door but *sign as*
  `dassiepay.net`.
- **The client field.** `incoming_token` (`open_payments/client.rs`) sends the grant request with
  `client.wallet_address = <main origin>/.well-known/pay`.
- **The receiving side.** The grant request's signature is checked with the key from
  `keys::client_key`. That function fetches `<wallet address>/jwks.json` through the node's
  guarded outbound client (`open_payments/keys.rs`, `fetch_key_set`). Any failure there is
  `401 invalid_client` "the client's keys: …" (`open_payments/auth.rs`, around line 340).
- **The resolver.** `outbound.rs` maps `localhost` and `*.localhost` to 127.0.0.1 when private
  addresses are allowed (dev). Every other name goes to the system resolver, so
  `<id>.dassiepay.net` resolves to the public front door.
- **Dassie knows this limit.** `payments.md`, "The wallet says when its name may reach no one": a
  node without a hostname is reachable at the default front door only while it keeps a connection
  to it. The wallet warns its owner "while the node is not connected to it, or keeps another relay
  or none". The demo's parents keep another relay (the `kidgarten.localhost` front door), so this
  is the documented case, not a bug in the harness or the SDK.
- **Peering and names stay local in the dev network.** The scenario's only bootstrap node is d5,
  and the front door says "no bootstrap nodes: no names are served" (run logs). The peer protocol
  (link states, node and name list hashes) goes to d5 over loopback.

## Run 1: the baseline, unpatched, correlated (runtime observation)

Network: `kidgarten-demo`, `DASSIE_LOG=debug`, `--port-offset 24000 --no-proxy --headless
--no-watch`. The loopback-only SNI forwarder (below) was on 443 for this run too. Every log line
got a UTC timestamp on receipt. Excerpt: [`s4-2b-logs/run1-baseline-excerpt.txt`](s4-2b-logs/run1-baseline-excerpt.txt).

- `d10 status` listed `…dassiepay.net/` first and `…kidgarten.localhost/` second.
- **No payment, 07:24:46Z ("is running") to 07:30:03Z.** No `connecting to` line for any
  non-loopback address from any node, and no line naming `dassiepay.net`. Peering happened in that
  window (d10: "1 peering begun", hub account in sync, 4 of 4 validators answering). The
  peer-protocol polling (`LinkStateRequest`, `NodeListHashRequest`, `NameListHashRequest`) went to
  d5 every minute.
- **One payment attempt.** `Flow.start_payment("o-d1-direct")` was called once, at 07:30:21.121Z.
  The harness recorded (`s4-2b-logs/record-run1-baseline.jsonl`):

  ```
  07:30:21.204 GET  https://d7.localhost:29007/pay/xrp                                   → 200
  07:30:21.258 POST https://d7.localhost:29007/gnap                         (incoming)   → 200
  07:30:21.265 POST https://d7.localhost:29007/incoming-payments                         → 201
  07:30:21.285 GET  https://uq3bwexk….kidgarten.localhost/pay/xrp          (via 443)    → 200
  07:30:21.299 POST https://uq3bwexk….kidgarten.localhost/gnap   (quote)   (via 443)    → 200
  07:30:21.946 POST https://uq3bwexk….kidgarten.localhost/quotes           (via 443)    → 400
       {"error":{"code":"invalid_request",
        "description":"the receiver cannot be read: the other wallet refused, with 401"}}
  ```

  and the nodes logged, in the same second:

  ```
  07:30:21.302Z [d10] connecting to 127.0.0.1:29007            ← d10 → d7 (reads the incoming payment)
  07:30:21.310Z [d10] reuse idle connection for ("https", d7.localhost:29007)   ← next request: the grant request
  07:30:21.339Z [d7]  connecting to 34.148.247.112:443
  07:30:21.471Z [d7]  connected to 34.148.247.112:443
  07:30:21.945Z [d7]  pooling idle connection for ("https", uq3bwexkvghmmwsvwi5rc72cdf62hw3zczt5fmi.dassiepay.net)
  07:30:21.945Z [d10] pooling idle connection for ("https", d7.localhost:29007)
  07:30:21.946      harness receives the 400
  ```

- In the whole run, this is the only connection to a non-loopback address and the only line naming
  `dassiepay.net`. The forwarder on 443 saw one connection (the harness, 07:30:21.272Z) and none
  from d7.
- **What the public host answers.** One manual request from this machine, made after the run:
  `GET https://uq3bwexk….dassiepay.net/.well-known/pay/jwks.json` → `503 application/json
  {"error":{"code":"unavailable","description":"the node is not connected to this front door"}}`
  from 34.148.247.112. *Inference:* d7 got the same answer, so `fetch_key_set` failed and d7 answered
  `401 invalid_client`. The log shows only the connection, not d7's answer.

*Inference, from the order and the source:* the request that triggers the public connection is
d10's GNAP grant request to d7's authorization server (`incoming_token`). d7 cannot verify its
signature without d10's key set, and it looks for that at the main name d10 sent.

### The owner's autopeering hypothesis, weighed

- Against it (*runtime observation*): no public connection while peering, hub joining and
  name-list polling ran for five minutes. The single public connection comes from the receiving
  node, inside the payment's grant request, to a host named after the *payer's* node ID.
- Against it (*source*): the scenario's bootstrap node and only registrar is d5 on loopback, and
  the scenario's front door reads no name lists.
- Public connections that do occur at start (*runtime observation*, run 2 and S4.2's run): every
  node fetches the XRP Ledger validator lists (`vl.ripple.com`, `unl.xrplf.org`) once at start
  (*source:* `crates/dassie-xrpl/src/validator_list.rs`). They have nothing to do with Open Payments
  or peering. Run 1 showed none of these fetches; why was not looked into.

## The smallest fix (source: the patch)

At the pin no setting makes a periphery node's main name the front door's (above). A hostname would
make it "a node with a hostname", which answers under that name alone and bypasses the front door,
and the dev certificates cover only `dN.localhost`. That is a different demo (*inference*,
untested). The smallest change that keeps the topology:

- **`DASSIE_DEV_MAIN_PUBLIC_NAME=1`** (`env.rs`): the first of `DASSIE_PUBLIC_NAMES` becomes the
  main name, ahead of the `dassiepay.net` one (`PublicNames`, `Names::with_main`,
  `open_payments/mod.rs`). Like
  `DASSIE_DEV_CORE_NODES`, a build without debug assertions refuses to start with it. Nothing else
  changes: the node still answers at its `dassiepay.net` name, and the client's signed-answer checks
  at `dassiepay.net` are untouched. `kidgarten.localhost` counts as "elsewhere", where answers are
  taken as they come, as for any front door the owner adds.
- **The scenario** sets it for each periphery node that has the scenario's front door as its relay
  (`apps/dev/src/scenario/mod.ts`).
- **Port 443** reaches the front door. Dassie's dev proxy cannot bind 127.0.0.1:443 unprivileged on
  macOS. A small forwarder bound to the wildcard address takes loopback clients only, reads the SNI
  with Dassie's own `readHello` (`apps/dev/src/proxy.ts`), and passes `*.kidgarten.localhost` to the
  front door's port (34300). It is not committed: it is 30 lines of session scaffolding
  (*design choice*). Its log is [`s4-2b-logs/forwarder-443.log`](s4-2b-logs/forwarder-443.log).
- Checks (*runtime observation*, on the exported form): `cargo test -p dassie-node --lib --
  open_payments:: env::` 44 passed, the two new tests among them
  (`the_first_added_name_can_be_the_main_one`, `the_main_public_name_is_a_dev_switch`);
  `--test rpc_frames --test peer_permits` passed; `cargo clippy -p dassie-node --all-targets` no
  warnings; `node --test apps/dev/src/scenario/scenarios_test.ts` 17 passed; `dprint check` on the
  changed files and `tsc -p apps/dev` clean. `git apply --check` of both patches in order on a clean
  `610efe75` passed.
- **Two forms.** Runs 1–2 used a first form, which passed the flag to the node with a separate
  field. Clippy then failed `Node::new` for length (72 of 70 lines), so the exported form carries
  the flag inside `PublicNames`; the behaviour is the same. Run 3 checked the exported form
  end to end (below).

## Run 2: patched, the two-tab flow from Safari (runtime observation)

Same network and flags, `--dassie` set to the patched debug binary, the forwarder on 443, and the
harness with `ORCH_FRONT_DOOR_PORT` unset, so its front-door traffic goes through 443 as Safari's
does. Excerpt: [`s4-2b-logs/run2-fix-excerpt.txt`](s4-2b-logs/run2-fix-excerpt.txt). Record:
[`s4-2b-logs/record-run2-fix.jsonl`](s4-2b-logs/record-run2-fix.jsonl).

- `d10 status` now listed `…kidgarten.localhost/` first. The wallet's payment pointer reads
  `$uq3bwexk….kidgarten.localhost` (`04`).
- **The quote passed.** "Review and pay 10.00 XRP" on `/pay/o-d1-direct` in Safari (`01`, `02`):

  ```
  07:31:38.626 GET  https://uq3bwexk….kidgarten.localhost/pay/xrp          (via 443)    → 200
  07:31:38.641 POST https://uq3bwexk….kidgarten.localhost/gnap   (quote)   (via 443)    → 200
  07:31:38.680 POST https://uq3bwexk….kidgarten.localhost/quotes           (via 443)    → 201  debit 10.101010102 XRP
  07:31:38.693 POST https://uq3bwexk….kidgarten.localhost/gnap   (outgoing, interactive) → 200
  ```

  with, in between, d7 fetching d10's key set through the run's front door:

  ```
  07:31:38.653Z [d7]  connecting to 127.0.0.1:443                      ← forwarder "pass sni=uq3bwexk….kidgarten.localhost" 07:31:38.654Z
  07:31:38.667Z [d10] serving a relayed stream client=hve7g6ca… relay=127.0.0.1:34300
  07:31:38.668Z [d7]  grant approved grant=78a2bdbc-… client=https://uq3bwexk….kidgarten.localhost/.well-known/pay
  07:31:38.692Z [d10] a grant waits for the owner grant=83403f23-… client=https://localhost:4443/client
  ```

  No line in run 2 names `dassiepay.net`.
- **Tab 1, the front door's waiting page** (`03`): "Approve this in your Dassie app", served under
  `uq3bwexk….kidgarten.localhost` through 443.
- **Tab 2, the parent's wallet** at `https://localhost:29010/`, logged in with d10's 20-word phrase
  from Dassie's public synthetic dev table (`apps/dev/src/vanity.ts`, index 9). The wallet showed
  "An app asks for access" (`04`), then the consent: "Dassie Flow harness
  (https://localhost:4443/client) asks to: Get quotes for payments; Send payments: up to XRP 11.11 …
  They receive XRP 10.00 … one payment request at d7.localhost:29007" (`05`). Approved (`06`);
  d10 logged "the owner decided a grant … approve=true" at 07:32:51Z.
- **Back to the app.** The waiting page in tab 1 did not move on (next point). The wallet's
  approved page offers "Back to localhost:4443". That link took Safari to the harness's `/finish`,
  and the harness verified the hash and continued:

  ```
  07:34:11.036 POST https://uq3bwexk….kidgarten.localhost/gnap/continue/83403f23-…   → 200
  07:34:11.061 POST https://uq3bwexk….kidgarten.localhost/quotes                     → 201
  07:34:11.069 POST https://uq3bwexk….kidgarten.localhost/outgoing-payments          → 201  sent 0
  07:34:14.170 GET  …/outgoing-payments/5a19efd7-…                                   → 200  sent 5.4 XRP
  07:34:17.169 GET  …/outgoing-payments/5a19efd7-…                                   → 200  sent 10.0 XRP
  07:34:19.590 GET  https://d7.localhost:29007/incoming-payments/b7db4a3b-…         → 200  received 10.000000000 XRP, completed true
  ```

  The payer screen read **paid**, "The collector's wallet confirmed 10.00 XRP" (`07`). d10's wallet
  lists "To d7.localhost:29007, Sent, −XRP 10.00" (`08`).
- **A second payment**, `/pay/o-d10-01` (a 20.00 XRP pledge, d10 → d7), had its waiting page
  opened in headless Chrome instead and was approved in the simulator's wallet. It completed:
  received 20.000000000 XRP, `completed: true`, sent 20.0 of a 20.202020203 XRP debit limit.

## Run 3: the exported patch, both kinds of parent (runtime observation)

Same setup with the binary built from the exported form; excerpt
[`s4-2b-logs/run3-final-excerpt.txt`](s4-2b-logs/run3-final-excerpt.txt), record
[`s4-2b-logs/record-run3-final.jsonl`](s4-2b-logs/record-run3-final.jsonl). `d8 status` and
`d10 status` listed their `kidgarten.localhost` name first. One attempt each, started from the
harness:

```
07:42:52.868 POST https://w6rppvwe….kidgarten.localhost/quotes   (Parent 1, DSUSD → school d6)  → 201  debit 45.454545455 USD
07:42:52.857Z [d6]  grant approved … client=https://w6rppvwe….kidgarten.localhost/.well-known/pay
07:42:53.179 POST https://uq3bwexk….kidgarten.localhost/quotes   (Parent 3, XRP → association d7) → 201  debit 10.101010102 XRP
07:42:53.168Z [d7]  grant approved … client=https://uq3bwexk….kidgarten.localhost/.well-known/pay
```

Both reached "a grant waits for the owner"; they were not approved, so these two were not paid.
No line in run 3 names `dassiepay.net`.

### The waiting page in Safari

- *Runtime observation:* in Safari the waiting page loaded (one connection through the forwarder at
  07:31:54.906Z), but d10 served no relayed stream for any of its `…/state` requests: none at all
  between the page load and the end of the run, including after the tab was brought back to the
  front. The same `…/state` URL, asked by `curl` through 443, answered `200` `{"state":"approved",
  "finish":"<redacted>"}` with `access-control-allow-origin: *`.
- *Runtime observation:* in headless Chrome (Google Chrome, driven by Dassie's own `puppeteer-core`)
  the same kind of page asked `…/state` every 2 s, 11 times, then went to
  `https://localhost:4443/finish?authorisation=…&hash=<redacted>&interact_ref=<redacted>` within the
  2 s after the approval ([`s4-2b-logs/chrome-waiting-page.log`](s4-2b-logs/chrome-waiting-page.log)).
  Dassie's own end-to-end test of this page runs in Chrome (*source:* `tests/e2e/front_door_test.ts`,
  step 4).
- *Source:* the page's policy is `connect-src 'self'` together with `sandbox allow-scripts`
  (`crates/dassie-node/src/front_door/consent.rs`), so the script runs in an opaque origin.
- *Runtime observation, Web Inspector:* run 4 (same setup, a fresh pending grant) opened the waiting
  page in Safari on the simulator and read its console and network through the simulator's Web
  Inspector service (`webinspectord_sim`, the service Safari's Develop menu connects to). A small
  client of its remote protocol enabled Console, Network and Runtime on the page's target, and
  changed nothing in the page. Every 2 s
  ([`s4-2b-logs/safari-inspector-waiting-page.txt`](s4-2b-logs/safari-inspector-waiting-page.txt)):

  ```
  net request GET https://uq3bwexk….kidgarten.localhost/gnap/interact/0a59b208-…/<key>/state
  console security error Refused to connect to https://uq3bwexk….kidgarten.localhost/gnap/interact/0a59b208-…/<key>/state
          because it does not appear in the connect-src directive of the Content Security Policy.
  console security error Blocked by Content Security Policy.
  console javascript error Fetch API cannot load …/state due to access control checks.
  net failed Blocked by Content Security Policy.
  ```

  The request is refused inside Safari, so it never reaches the front door. That matches the
  forwarder and d10 logs of run 2.
- *Runtime observation, minimal reproduction:* a local page (`https://localhost:4445/csp/<v>`) that
  fetches its own path plus `/state` once, served under four policies. Each policy had the page's
  other directives, with `script-src 'unsafe-inline'` in place of the hash
  ([`s4-2b-logs/csp-repro-safari-chrome.txt`](s4-2b-logs/csp-repro-safari-chrome.txt); the server
  logged which requests arrived):

  | Policy | Safari, iOS 27.2 simulator | Chrome 158 |
  |---|---|---|
  | a. `connect-src 'self'; sandbox allow-scripts` (Dassie's form) | **refused**: "does not appear in the connect-src directive" | fetched (`Origin: null`) |
  | b. `connect-src 'self'`, no sandbox | fetched | fetched |
  | c. `connect-src https://localhost:4445; sandbox allow-scripts` | fetched (`Origin: null`) | fetched |
  | d. `connect-src 'self'; sandbox allow-scripts allow-same-origin` | fetched | fetched (warns that the sandbox can be escaped) |

  So the cause is the combination: in Safari, `'self'` in `connect-src` matches nothing once the
  sandbox gives the page an opaque origin. Chrome matches `'self'` against the page's URL.
- **The fix** ([`../patches/front-door-consent-csp.patch`](../patches/front-door-consent-csp.patch),
  *source*): `crates/dassie-node/src/front_door/consent.rs` builds the page's policy for each
  answer, `policy(host)`, with `connect-src 'self' https://<name>`: the name the front door answers
  under, written out beside `'self'` (variant c). The sandbox stays, and so does the page's separate
  origin, which `allow-same-origin` (variant d) would give up. A host that is not a plain name gets
  `'self'` alone, and a header that could not be written falls back to `default-src 'none';
  sandbox`, so nothing runs rather than everything. It applies alone on `610efe75` and does not
  depend on the other two patches. Checks (*runtime observation*): `cargo test -p dassie-node --lib
  -- front_door::` 33 passed (one new test); clippy clean. Dassie's Chrome end-to-end test
  `tests/e2e/front_door_test.ts` passed on `610efe75` with only this patch ("an app spends from a node
  without a hostname, with consent in its wallet"). `cargo test -p dassie-node --test front_door`
  had 9 of 10 pass, with and without the patch. The other,
  `a_grant_asked_through_the_front_door_follows_the_owners_decision`, failed **at the unpatched pin
  too**, and so did `op_names.rs`, `a_pending_grant_keeps_its_name`. Cause, found later (runtime
  observation): macOS refuses Dassie's test certificate, issued for 36500 days, as "validity period
  … exceeds the maximum allowed" (`-67901`). The node's outbound client uses the platform verifier
  (`outbound.rs`, *source*). With the leaf reissued for 800 days, all 10 `front_door` and 4 `op_names`
  tests passed. Dassie's Nix dev shells exist for Linux only (`flake.nix`, *source*). Run in that dev
  shell (`aarch64-linux`, a `nixos/nix` container on the same Mac), both suites passed at the
  unpatched pin with the original certificate. With all three patches applied they passed too
  (`front_door` 10, `op_names` 4, `peer_permits` 1, `rpc_frames` 4, and 77 unit tests of
  `front_door::`, `open_payments::` and `env::`), and `cargo clippy -p dassie-node --all-targets`
  printed no warning
  ([`s4-2b-logs/nix-dev-shell-linux-tests.txt`](s4-2b-logs/nix-dev-shell-linux-tests.txt)). So the
  failure is a macOS artifact, not a fault of the patches or of Dassie on its supported platform
  (`../notes/dassie-issue-drafts.md`).
- **Run 5, the fix in Safari** (*runtime observation*,
  [`s4-2b-logs/run5-csp-fix-excerpt.txt`](s4-2b-logs/run5-csp-fix-excerpt.txt), record
  [`s4-2b-logs/record-run5-csp-fix.jsonl`](s4-2b-logs/record-run5-csp-fix.jsonl)). The front door
  served `connect-src 'self' https://uq3bwexk….kidgarten.localhost`. The waiting page's console showed
  no message, and Network showed `GET …/state → 200` every 2 s. The owner approved in the wallet tab
  at 08:02:48.9Z. The waiting tab, in the background, went to the harness's `/finish` by itself: the
  harness continued the grant at 08:02:50.511, and Safari's tab list then showed that tab at
  `/pay/o-d1-direct?returned=ok`. d7 reported 10.000000000 XRP received, `completed: true`
  (`09`). The first quote of that run, at 08:01:01, returned 502 "no route to the receiver" while
  the network was still settling (d7 not yet peered with d5). "Ask my wallet again" 19 s later
  passed.
- Filed upstream as [justmoon/dassie#870](https://github.com/justmoon/dassie/issues/870), with the patch as pull request [justmoon/dassie#871](https://github.com/justmoon/dassie/pull/871). The pull request also gains one sentence in `spec/areas/http.md#front-doors` on why the name is written out.
- This is a Dassie front-door finding, not a harness fault. Without the patch, the demo uses the
  wallet's own "Back to the app" link. The harness's step 3 ("Come back here") already tells the
  payer to return.

## Should the demo run online on a real domain?

**Recommendation: no, not to fix this. Keep the local network, with the patch and the 443
forwarder, for the demo.** Reasons, by label:

- *Source:* a real domain does not change the main name. A periphery node behind our own front door
  at `kidgarten.example` would still sign as `<id>.dassiepay.net`, and other wallets would still look
  for its keys there. So an online deployment with its own front door has the same 401, unless
  either:
  1. **the parents' nodes keep the default relay** (`relay.dassiepay.net`, built into the binary,
     `spec/decisions/default-relay.md`), so their main name reaches them and no patch is needed.
     The cost: the payment path depends on a front door we do not run. That front door terminates
     TLS and sees the requests and answers, including incoming payments' STREAM secrets
     (`spec/areas/http.md`, "What it sees"). *Untested.* The dev environment deliberately sets
     `DASSIE_RELAY=""` to stay off it (`apps/dev/src/scenario/node.ts`); or
  2. **Dassie lets a chosen front door's name be the main one** in release builds. Our switch is
     debug-only by design, so it does not carry to a release deployment. That is an upstream
     design question: the spec says a main name never changes with the lists, because other wallets
     know the node by it.
- *Source:* the other way online, **parents' nodes with hostnames**, answers "under it alone" and
  removes the front door from the story. That is a different topology from the demo's (parents
  without a public address).
- *Inference:* online costs, on top of the above: hosts with a public address and port 443 for
  every core node and the front door; DNS, including a wildcard for `*.<domain>` and its certificate
  (ACME, `spec/areas/http.md#acme`); `resources/front-door/` units; and keeping test-only assets and
  synthetic data clearly marked on a public URL. In return, judges could click through without a
  local setup. Since phones would reach real HTTPS names, the Safari waiting-page gap would show
  there too.
- *Inference:* if an online demo is wanted later, the smallest honest form is option 1: core nodes
  (Kidgarten, school, association) with hostnames on a real domain, and parents' nodes on the
  default relay. Try it on the test network before relying on it.

## What this did not cover

- Parent 1 (d8, DSUSD) passed the quote in run 3 but was not paid; Parent 2 (d9) was not tried.
  *Inference:* the same path, since the scenario sets the switch on every periphery node that uses
  its front door.
- The hostname alternative and the default-relay alternative were not run.
- The waiting-page fix was checked in Safari on the iOS 27.2 simulator and headless Chrome 158;
  not in Firefox, nor on a physical iPhone.
