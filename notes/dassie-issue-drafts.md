# Drafts of issues for Dassie

Drafts of issues to file in Dassie's repository, from the findings in
[`../evidence/s4-2b-periphery-names.md`](../evidence/s4-2b-periphery-names.md). They are written to
stand alone, for a reader who has only Dassie, and follow the shape of the issues already open there
(what happens, how it showed, expected, cause with paths and spec citations, how to reproduce,
version seen). Issue 1 is filed as [justmoon/dassie#870](https://github.com/justmoon/dassie/issues/870), with its fix as pull request [justmoon/dassie#871](https://github.com/justmoon/dassie/pull/871). Issues 2 and 3 are ready and are to be filed after the demo.

Labels: **source** (Dassie `610efe75`, version 0.4.5, paths relative to its repository), **runtime
observation** (this project's evidence), **inference**.

## How Dassie takes issues and changes (source)

- Its repository has no issue template, `CONTRIBUTING` or security policy file (GitHub's community
  profile lists none), and issues are open. Outside contributors file issues in the shape above.
- `AGENTS.md`: every change goes through a pull request; CI validates it. A change to what a part
  guarantees updates its area doc in the same pull request, a choice between real alternatives adds
  a decision in `spec/decisions/`, and work not built yet goes in `spec/roadmap.md`. Cite the spec by
  path and heading; `node --test scripts/spec_test.ts` checks citations. A change an owner or
  operator sees updates `apps/website/docs/` in the same pull request. Build and test in the Nix dev
  shell (`nix develop --command …`).
- None of these is a vulnerability: the first fails closed and the second is a documented limit. So
  a public issue is the right channel (*inference*).

## 1. The front door's consent page never moves on in Safari

**Kind:** bug, with a fix ready as a pull request (`patches/front-door-consent-csp.patch` here). **Filed:** [#870](https://github.com/justmoon/dassie/issues/870), fix in [#871](https://github.com/justmoon/dassie/pull/871).

**What happens.** An app sends the owner of a node without a hostname to
`https://<name>/gnap/interact/{id}/{key}` on its front door. In Safari, the page stays at "Waiting
for the owner to decide…" after the owner approves in their app. It never takes the browser to the
finish URI, and the app is left waiting. In Chrome the same page moves on within two seconds.

**How it showed** (runtime observation; Safari on the iOS 27.2 simulator, Web Inspector console),
every 2 s:

```
Refused to connect to https://<name>/gnap/interact/<id>/<key>/state because it does not appear in
the connect-src directive of the Content Security Policy.
Fetch API cannot load https://<name>/gnap/interact/<id>/<key>/state due to access control checks.
```

The request never leaves the browser; the front door and the node see none.

**Cause.** `crates/dassie-node/src/front_door/consent.rs`, `CONTENT_SECURITY_POLICY`, has
`connect-src 'self'` and `sandbox allow-scripts`. The sandbox gives the page an opaque origin. Safari
matches `'self'` against that origin, so it matches nothing; Chrome matches it against the page's URL.
A page that fetches its own `/state` under four policies, in both browsers (runtime observation):

| Policy | Safari | Chrome |
|---|---|---|
| `connect-src 'self'; sandbox allow-scripts` (as now) | refused | fetched |
| `connect-src 'self'`, no sandbox | fetched | fetched |
| `connect-src https://<host>; sandbox allow-scripts` | fetched | fetched |
| `connect-src 'self'; sandbox allow-scripts allow-same-origin` | fetched | fetched (warns the sandbox can be escaped) |

**Expected.** As `spec/areas/http.md#front-doors` says of the consent page, "a fetch from its own
name": the page reaches its own name's `/state` in every browser.

**Suggested fix.** Build the policy per answer with the name the front door answers under:
`connect-src 'self' https://<name>`. Keep the sandbox (not `allow-same-origin`, which would give the
page the name's origin). Fall back to the most restrictive policy if the header cannot be written.
The patch does this, adds a unit test, and updates the assertion in
`crates/dassie-node/tests/front_door.rs`. With it, `cargo test -p dassie-node --lib -- front_door::`
and `tests/e2e/front_door_test.ts` (Chrome) pass. In Safari the page moved on by itself and the
payment completed (runtime observation). The spec text already says what the fix does; a sentence on
why the name is written out could go in `http.md#front-doors`.

**Worth adding:** the end-to-end test drives Chrome only, so a WebKit run of the consent page would
have caught this.

**To reproduce.** Start a front door and a node behind it (as `tests/e2e/front_door_test.ts` does),
ask for an interactive grant through the front door, open the interaction URL in Safari, and approve
in the wallet.

Seen on 0.4.5 (`610efe75`).

## 2. A node behind a front door other than `dassiepay.net` cannot pay as an Open Payments client

**Status: ready, to file after the demo.** Final text below, checked on Dassie `610efe75` (upstream `main` was still that commit): no duplicate among Dassie's issues, and every spec anchor and code location exists. File it as it stands, after checking `main` again. Kind: design question; no pull request, since it wants a decision from the maintainers. Not needed for the demo, which runs with [`../patches/periphery-main-name.patch`](../patches/periphery-main-name.patch) (debug builds only).

Title: *A node behind a front door other than dassiepay.net cannot pay as an Open Payments client*

### What happens

A node without a hostname that keeps a front door other than `dassiepay.net` as its relay (`DASSIE_RELAY` naming it, its name there in `DASSIE_PUBLIC_NAMES`) is reached and paid at that front door. But it cannot pay another wallet over Open Payments: every grant request it makes as a client is refused. Quoting a payment to an incoming payment on another node answers

```
400 {"error":{"code":"invalid_request","description":"the receiver cannot be read: the other wallet refused, with 401"}}
```

### How it showed

A dev network with a front door of its own (domain `kidgarten.localhost`), a periphery node pinned to a core node, and the receiving node with a hostname. Timestamps from the nodes' debug logs:

- the payer's request to the receiving node's `/gnap` arrives;
- 30 ms later the receiving node connects to the public `dassiepay.net` front door, to fetch `https://<payer's node ID>.dassiepay.net/.well-known/pay/jwks.json`;
- that front door answers `503 {"error":{"code":"unavailable","description":"the node is not connected to this front door"}}`;
- the payer's quote fails 1 ms after that connection ends, with the 401 above. Without the key set the receiving node refuses the grant with `401 invalid_client` (`open_payments/auth.rs`, which answers "the client's keys: …" when it cannot get them).

No other connection left the machine in a five-minute run with peering and hub joining. With the node's front-door name as its main name (a local patch), the receiving node fetched the key set through the run's front door, the grant was approved, and the payment completed.

### Cause

- `spec/areas/payments.md#the-nodes-names`: "The first name is the main one: the node's name to its owner, and as a client of other wallets". For a node without a hostname the first name is always `<node ID>.dassiepay.net` (`Names::new` in `crates/dassie-node/src/open_payments/mod.rs`), whatever its relay; names its owner adds come after it.
- `open_payments/client.rs` (`incoming_token`) sends that main name as the grant's `client`, so the other wallet looks for the node's keys there.
- `spec/areas/node.md#a-chosen-relay` and `spec/areas/http.md#front-doors` support a front door other than the default, and a node keeps one relay, so the node's `dassiepay.net` name then reaches no one. `payments.md#the-nodes-names` says so ("The wallet says when its name may reach no one"), and `tests/e2e/front_door_test.ts` notes it too ("a node reads another node's as an Open Payments client known by its main name, `<node ID>.dassiepay.net`, whose key the other node would fetch from the public front door, which no test reaches").

What the spec does not say is the consequence: such a node can be paid but cannot pay another wallet over Open Payments, and no test covers a node behind another front door acting as a client.

### Options

This is a choice between real alternatives, so it may want a decision in `spec/decisions/` rather than a fix:

1. **The chosen front door's name is the main one** when the node's relay is a front door at which it is named (an added name `<node ID>.<that domain>`). Other wallets would then know the node by that name, which `payments.md#the-nodes-names` weighs against ("Changing it changes how other wallets know the node").
2. **The owner chooses the main name** among the names they added, and the wallet warns that other wallets will know the node by the new name.
3. **Keep the rule and say it:** `payments.md#the-node-as-a-client`, the wallet's warning and the docs state that a node on another front door cannot pay other wallets over Open Payments.

For dev networks, option 1 could apply to a scenario's own front door alone (`ScenarioOptions.frontDoor`), behind a switch only a debug build takes, as `DASSIE_DEV_CORE_NODES` is. That is what we did locally to run a periphery payer end to end; happy to share it, but it is not a proposal for the design.

### To reproduce

Start a scenario with a front door (`ScenarioOptions.frontDoor`, as `tests/e2e/front_door_test.ts` does) and a node with a hostname. Through the front door, have the periphery node quote a payment to an incoming payment on the other node.

Seen on 0.4.5 (`610efe75`).

## 3. "The other wallet refused, with 401" hides why

**Status: ready, to file after the demo, after issue 2,** whose number replaces "issue 2" in the text. Kind: small improvement to an error message; no pull request. It changes no behaviour, so nothing waits on it.

Title: *'The other wallet refused, with 401' drops the other wallet's reason*

### What happens

When another wallet refuses a request the node makes as an Open Payments client, the node reports only the status:

```
the receiver cannot be read: the other wallet refused, with 401
```

The other wallet's answer said why, in the specs' error form, but the node drops it. In issue 2 the receiving node could not get the payer's keys at its name, and `open_payments/auth.rs` answers that case with `401 invalid_client`, "the client's keys: …". The owner, or the app that asked, sees only a 401 from another wallet. That reads as an authorization problem of the app's own, not as the node's name being unreachable.

### Cause

`crates/dassie-node/src/open_payments/client.rs`, `parse`, turns any unexpected status into `ClientError::Refused(response.status)` and leaves the body; `Refused` displays as "the other wallet refused, with {status}".

### Expected

Carry the other wallet's `error.code` and `description` into the message when its body has them, for example:

```
the other wallet refused, with 401 invalid_client: the client's keys: …
```

Bounded in length, and with control and direction-changing characters removed, as the owner's Send treats other wallets' text (`spec/areas/payments.md#the-owners-send`). A body that is not in that form keeps today's message.

Seen on 0.4.5 (`610efe75`).

## Not an issue: two integration tests that fail on macOS

`crates/dassie-node/tests/front_door.rs`,
`a_grant_asked_through_the_front_door_follows_the_owners_decision`, and `tests/op_names.rs`,
`a_pending_grant_keeps_its_name`, fail on a Mac at `610efe75` with 401 "the client's keys: … client
error (Connect)". They fail with or without this project's patches.

- *Runtime observation:* with hyper's full error, the cause is the TLS check: "“localhost” certificate
  is not standards compliant: -67901". On macOS that code means "The validity period in the
  certificate exceeds the maximum allowed" (`security error -67901`).
- *Source:* the node's outbound HTTPS client verifies with `rustls_platform_verifier`
  (`crates/dassie-node/src/outbound.rs`), which on macOS uses Apple's certificate checks.
  `testdata/tls/make-certs.sh` issues the test leaf `localhost` for 36500 days. Both tests have a node
  fetch the client's key set from a node serving that certificate.
- *Runtime observation:* with the leaf reissued locally for 800 days, then restored, all 10
  `front_door` tests and all 4 `op_names` tests passed.
- *Source:* Dassie supports Linux only for this. Its flake defines dev shells for `x86_64-linux`
  and `aarch64-linux` alone, its CI runs on Ubuntu, and `spec/areas/desktop.md` says the desktop node
  is built for Linux. So the Nix dev shell `AGENTS.md` asks for does not exist on a Mac.
- *Runtime observation:* Dassie's own dev shell (`nix develop`, `aarch64-linux`, in a `nixos/nix`
  container on the same Mac) passes both suites at the unpatched pin with the original 100-year
  certificate: `front_door` 10 of 10, `op_names` 4 of 4
  ([`../evidence/s4-2b-logs/nix-dev-shell-linux-tests.txt`](../evidence/s4-2b-logs/nix-dev-shell-linux-tests.txt)).
  The failure is macOS's alone.
- **Do not file** as a bug. If Dassie ever supports macOS, the test leaf would need a validity of
  at most 825 days, and so a reissue every two years. That is a maintenance trade-off for Dassie to
  weigh, not a defect.
