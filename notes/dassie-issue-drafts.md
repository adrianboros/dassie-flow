# Drafts of issues for Dassie

Drafts of issues to file in Dassie's repository, from the findings in
[`../evidence/s4-2b-periphery-names.md`](../evidence/s4-2b-periphery-names.md). They are written to
stand alone, for a reader who has only Dassie, and follow the shape of the issues already open there
(what happens, how it showed, expected, cause with paths and spec citations, how to reproduce,
version seen). Issue 1 is filed as [justmoon/dassie#870](https://github.com/justmoon/dassie/issues/870), with its fix as pull request [justmoon/dassie#871](https://github.com/justmoon/dassie/pull/871). Issues 2 and 3 were filed before the demo, on 15 Dec 2026, with the owner's approval: [justmoon/dassie#872](https://github.com/justmoon/dassie/issues/872) and [justmoon/dassie#873](https://github.com/justmoon/dassie/issues/873), with issue 3's fix as pull request [justmoon/dassie#874](https://github.com/justmoon/dassie/pull/874). Issue 4, from [`../evidence/s6-1-f6.md`](../evidence/s6-1-f6.md), is a draft for review.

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

**Status: filed on 15 Dec 2026, with the owner's approval, as [justmoon/dassie#872](https://github.com/justmoon/dassie/issues/872).** Checked on Dassie `610efe75`, which was still upstream `main`: no duplicate, every citation exists. **Issue only, no pull request:** under Dassie's rules (`AGENTS.md`, `spec/README.md`) a choice between real alternatives is a decision in `spec/decisions/` before the code, and the choice is the maintainers'. The issue proposes that decision in their decisions' shape, and points at the line of `spec/decisions/default-relay.md` that our runs contradict. It also carries the S4.3 gate's finding that a chosen main name must keep the signed-answer check. Not needed for the demo, which runs with [`../patches/periphery-main-name.patch`](../patches/periphery-main-name.patch) (debug builds only).

Title: *A node behind a front door other than dassiepay.net cannot pay as an Open Payments client*

### What happens

A node without a hostname that keeps a front door other than `dassiepay.net` as its relay (`DASSIE_RELAY` naming it, its name there in `DASSIE_PUBLIC_NAMES`) is reached and paid at that front door. But it cannot pay another wallet over Open Payments: every grant request it makes as a client is refused. Quoting a payment to an incoming payment on another node answers

```
400 {"error":{"code":"invalid_request","description":"the receiver cannot be read: the other wallet refused, with 401"}}
```

Paying STREAM credentials still works, since no grant is involved.

### How it showed

A dev network with a front door of its own (domain `kidgarten.localhost`), a periphery node pinned to a core node, and the receiving node with a hostname. Timestamps from the nodes' debug logs:

- the payer's request to the receiving node's `/gnap` arrives;
- 30 ms later the receiving node connects to the public `dassiepay.net` front door, to fetch `https://<payer's node ID>.dassiepay.net/.well-known/pay/jwks.json`;
- that front door answers `503 {"error":{"code":"unavailable","description":"the node is not connected to this front door"}}`;
- the payer's quote fails 1 ms after that connection ends, with the 401 above. Without the key set the receiving node refuses the grant with `401 invalid_client` (`open_payments/auth.rs`, "the client's keys: …").

No other connection left the machine in a five-minute run with peering and hub joining. With the node's front-door name as its main name (a local, debug-only patch), the receiving node fetched the key set through the run's front door, the grant was approved, and the payment completed.

### Cause

- `spec/areas/payments.md#the-nodes-names`: "The first name is the main one: the node's name to its owner, and as a client of other wallets". For a node without a hostname the first name is always `<node ID>.dassiepay.net` (`Names::new` in `crates/dassie-node/src/open_payments/mod.rs`), whatever its relay; names its owner adds come after it.
- `open_payments/client.rs` (`incoming_token`) sends that main name as the grant's `client`, so the other wallet looks for the node's keys there.
- `spec/areas/node.md#a-chosen-relay` and `spec/areas/http.md#front-doors` support a front door other than the default, and a node keeps one relay, so its `dassiepay.net` name then reaches no one. `payments.md#the-nodes-names` says so ("The wallet says when its name may reach no one"), and `tests/e2e/front_door_test.ts` keeps its incoming payment on the periphery node for this reason ("a node reads another node's as an Open Payments client known by its main name, `<node ID>.dassiepay.net`, whose key the other node would fetch from the public front door, which no test reaches").

### Where the spec and this differ

`spec/decisions/default-relay.md`, under *Accepted*, says that while the default front door is down "Nothing else depends on it: peering, sending, the wallet and names the owner added through another front door work without it." For a node without a hostname, sending to another wallet over Open Payments does depend on it: its key set is fetched there. And for a node that chose another front door, it never works. No area doc says that such a node can be paid but cannot pay other wallets over Open Payments, and no test covers a node behind another front door acting as a client.

### A proposed decision

This is a choice between real alternatives, so it wants a decision in `spec/decisions/` before code. In the shape of the decisions there:

**Facts.** A node without a hostname signs as a client by its main name; its main name is always its `dassiepay.net` one; a node keeps one relay; other wallets find a client's keys at its wallet address; and the node's client takes an answer under `dassiepay.net` only when signed by the node of the host's ID or the name's holder, but "elsewhere, at other wallets and owners' domains, answers are taken as they come" (`payments.md#signed-responses`).

**Options.**

1. *The chosen front door's name is the main one,* when the node's relay is a front door at which it is named (an added name `<node ID>.<that domain>`). Other wallets then know the node by that name, which `payments.md#the-nodes-names` weighs against ("Changing it changes how other wallets know the node"). **It must keep the signed-answer check:** under any domain but `dassiepay.net` a client takes answers as they come, so a node fetching such a client's key set would trust whatever that front door serves, and the front door's operator could substitute the keys and act as the client. The check that `dassiepay.net` hosts get (signed by the node of the host's ID) would have to apply to the chosen front door's domain too, which needs the node to know that domain is a front door (its relay entry says so).
2. *The owner chooses the main name* among the names they added, with the wallet warning that other wallets will know the node by it. The same signed-answer condition applies.
3. *Keep the rule and say it:* `payments.md#the-node-as-a-client`, `default-relay.md`'s *Accepted*, the wallet's relay warning and the docs state that a node on another front door cannot pay other wallets over Open Payments, only STREAM credentials.

For dev networks, option 1 could apply to a scenario's own front door alone (`ScenarioOptions.frontDoor`), behind a switch only a debug build takes, as `DASSIE_DEV_CORE_NODES` is. We did that locally to run a periphery payer end to end. It skips the signed-answer check, which is fine on one machine and not for a release, so it is not proposed as the design.

### To reproduce

Start a scenario with a front door (`ScenarioOptions.frontDoor`, as `tests/e2e/front_door_test.ts` does) and a node with a hostname. Through the front door, have the periphery node quote a payment to an incoming payment on the other node.

Seen on 0.4.5 (`610efe75`).

## 3. "The other wallet refused, with 401" hides why

**Status: filed on 15 Dec 2026, with the owner's approval, as [justmoon/dassie#873](https://github.com/justmoon/dassie/issues/873), with its fix as pull request [justmoon/dassie#874](https://github.com/justmoon/dassie/pull/874).** **With a pull request,** as issue 1: [`../patches/client-refusal-reason.patch`](../patches/client-refusal-reason.patch), applies alone on `610efe75`. Code, its test and the spec change go together, as Dassie's rules ask. Dassie's checks pass in its dev shell: fmt, workspace clippy with `-D warnings`, all `dassie-node` tests, and the spec, docs and map tests. `node --run check` passes on macOS.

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

A pull request with this follows.

Seen on 0.4.5 (`610efe75`).

### The pull request for issue 3

Title: *fix(payments): say why another wallet refused the node as a client*

Fixes issue 3.

#### Why

When another wallet refuses a request the node makes as an Open Payments client, the node reports only the status ("the other wallet refused, with 401"), though the answer says why in the specs' error form. A node that cannot get its own keys fetched (`invalid_client`, "the client's keys: …") then looks, to its owner and to the app that asked, like an app without a grant. Issue 2 is one case.

#### What changes

- **Client** (`open_payments/client.rs`): `ClientError::Refused` carries the other wallet's reason beside the status, and `parse` reads it from the answer: `error.code` and `error.description`, or a GNAP code alone (`"error": "<code>"`). It shows as "the other wallet refused, with 401 invalid_client: the client's keys: …". An answer without a reason in that form keeps today's message.
- **Other wallets' text, one cleaner:** the reason goes through `plain`, the filter the owner's Send already applies to other wallets' public names and descriptions (no control or direction-changing characters), moved from `rpc/send.rs` beside the client so both use it. It is cut at `MAX_REFUSAL_CHARS` (256 characters).
- `spending.rs` and `rpc/send.rs` match the two-field variant; the status codes they map to are unchanged.
- **Spec:** `payments.md#the-node-as-a-client` gains "A refusal says why"; `#the-owners-send` lists a refusal's reason among the other wallets' text that is cleaned.

#### Choices and trade-offs

- **Another wallet's words reach the node's own answers.** A quote whose receiver refused now carries that wallet's reason in the node's error to the client app, not only to the owner. It is cleaned, bounded and JSON-encoded like any description the node writes, and it is what the app needs to tell "my grant is wrong" from "the payer's node cannot be reached as a client". Logging it alone would leave the app and the owner where they are now.
- **No decision file:** no real alternative was weighed beyond passing the reason on or not.
- **No docs page changes:** the docs quote no client error text, and the errors page lists ILP reject codes only.

#### Tests

The test that would have caught it: `a_refusal_says_why_when_the_other_wallet_does` (`open_payments/client.rs`) parses refusals in the error form and as a GNAP code, strips control and direction-changing characters, bounds a long reason, and keeps the status alone for bodies without a reason.

In the dev shell (`nix develop`, aarch64-linux):

- `cargo fmt --check`
- `cargo clippy --all-targets -- -D warnings` (workspace)
- `cargo test -p dassie-node` (the whole crate)
- `node --test scripts/spec_test.ts`, `node --test apps/website/docs_test.ts`, `node --test apps/website/src/architecture/map_test.ts`

And `node --run build:wasm && node --run check` (on macOS, outside the dev shell, which has no darwin shell).

## 4. A node set up again from its phrase cannot settle with a peer it settled with before

**Status: drafted on 14 Dec 2026 from [`../evidence/s6-1-f6.md`](../evidence/s6-1-f6.md), then checked on 15 Dec 2026 in [`../evidence/s15dec-issue4-proof.md`](../evidence/s15dec-issue4-proof.md): upstream `main` is still `610efe75` and no issue or pull request covers it. The proof reproduces the refusals at the unpatched pin but does not show this draft's cause, and refutes "cannot pay at all"; file the corrected text in that file's last section, not the text below. Not filed.** **Issue only, no pull request:** what should happen is a choice between real alternatives (below), so it is the maintainers'. Seen once, with one node; the cause is an inference from the spec, which the refusals do not confirm.

Title: *A node set up again from its phrase cannot settle with a peer it settled with before*

### What happens

A node set up again from its phrase alone, on an empty data directory, gets its node ID, its XRP Ledger account and its hub account back with their balances, as the backup page says. It then peers with a node it settled with before the loss, and cannot pay through it: the former peer keeps sending it a settlement with the sequence their channel had reached, the restored node refuses it each time, and the peering ends for want of room. The owner's wallet shows no reason.

### How it showed

A dev network (`kidgarten-demo`, a scenario of our own on two hubs), a periphery node pinned to one core node as its only uplink. The periphery node was stopped, its data directory moved aside, and the node set up again with `dassie setup --passphrase-file <phrase>`, then given the network's ledger and hub configuration with `dassie setup` again (the dev network has no default hub). From the nodes' logs:

- the restored node read the same node ID, the same owner book (851.137642 XRP) and the same hub account (95.936658 XRP) as before; no grants, payments or holds;
- the core node sent it a settlement (`settling … amount=308668000`, funding a hold toward it) as **sequence 4** of their channel, and logged `sequence=4 status=400` **90 times in 13 minutes**;
- the restored node asked the core node to settle 26 times and was answered each time, but its room toward the core node stayed short of a packet; it withdrew the peer and ended the peering (`reason=ShortOfRoom`), peered again once seven minutes later, and lost it the same way;
- six payments from the restored node were refused at the quote ("the rate to the receiver could not be measured", then "there is no route to the recipient"). No payment was made.

Not tried: a peer the node never settled with; a restore from a copy of the data directory; spending or withdrawing the restored balances by another way.

### Cause (inference from the spec; the 400 answers give no reason)

- `spec/areas/settlement.md` (settlement channels): "A channel belongs to the pair of nodes, not to a peering: it outlives the peering and the node's entry in the node table"; each `settlement` message "carries a sequence per sender and recipient that never resets"; the sender sends it "again until it is acknowledged, across restarts"; and the receiver "applies only the next sequence … and refuses anything else".
- A channel left idle closes to disk, and "Its row stays on disk with its sequences" (same section), so the former peer keeps them however long the node was gone.
- A node set up from its phrase has empty books (`apps/website/docs/node/backup/index.html`: "It starts with empty books: no peerings, no record of what peers owed it or it owed them"), so it has no channel and expects the first sequence. The former peer's sequence 4 is then "anything else", refused for ever.
- The owner RPC lists settlement channels (`ListSettlementChannels`, `proto/dassie/owner/v1/transport.proto`) and has no method that resets or forgets one, so neither operator has a step that fixes it (a search of that file).

### Where the docs and this differ

The backup page tells the owner that the phrase brings back the node ID, the XRP Ledger accounts "with what they hold" and the hub keys, and to add ledgers and hubs again. It does not say that the node cannot then settle with the peers it had, which for a periphery node pinned to one uplink means it cannot pay at all.

### Options

1. *A restored node takes the former peer's sequence* when it has no channel row for that peer: the first settlement it sees sets the channel's start. This weakens exactly-once delivery for a node that lost its data, which may be acceptable since it lost its books too, but it is a change to what the channel guarantees.
2. *The former peer resets the channel* when the other node presents a new session with no record of it (a peering handshake flag), dropping what was on its way, with what that means for the books of both.
3. *An operator method to forget a channel* with a named node, used by hand after a restore.
4. *Keep the rule and say it:* the backup page and `settlement.md` state that a node restored from its phrase alone cannot settle with former peers, and that the data copy is what keeps that.

### To reproduce

A hub scenario with a periphery node pinned to a core node. Make a few payments so they settle (their channel passes sequence 1). Stop the periphery node, start it on an empty data directory with the same settings, run `dassie setup --passphrase-file`, give it the ledger and hub configuration, and watch the core node's log for the settlement's sequence and the restored node's answers.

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
