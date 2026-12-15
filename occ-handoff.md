# Integration handoff: what a payment orchestrator needs from a Dassie / Open Payments adapter

For the OCC team, and for anyone building a payment orchestrator for a community application on top
of Open Payments wallets that may be Dassie nodes. It says what this project's harness ended up
needing from a payment provider, and what it learned on a Dassie network. It implements nothing of
OCC and assumes nothing about it. It can be read alone; every conclusion names the file in this
repository that shows it.

14 December 2026 · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with [`patches/`](patches/) ·
the Open Payments Elixir SDK `open_payments_elixir` 1.0.1 · a local network with test assets only
([`notes/demo-network.md`](notes/demo-network.md)).

**Labels.** *Source* (Dassie's spec or code at the pin, by path; Dassie paths start `spec/`,
`crates/`, `apps/`), *inference*, *runtime observation* (a run, with its evidence file), and
*decision* (a design choice of this project, open to challenge). Each statement carries one.

## 1. What to take, in one page

1. **Use a thin adapter with one output shape.** The orchestrator talks to an adapter that turns
   a provider's protocol into ten operations and reports every fact about a payment request as an
   *observation*. The adapter holds no money rule (*decision*; [`notes/adapter-contract.md`](notes/adapter-contract.md),
   schema [`notes/adapter-contract.schema.json`](notes/adapter-contract.schema.json), 40 examples that
   validate or fail as they should).
2. **Credit only what the receiving side reports.** Payer-side results are diagnostics. A finished,
   successful Dassie payment reports `sentAmount` below its `debitAmount` and no completed flag, so
   the payer's side alone cannot say "paid" (*runtime observation*, [`evidence/s5-1-d4-balanced.md`](evidence/s5-1-d4-balanced.md)).
3. **Observations are levels, not increments.** Applying the same one twice, out of order or late
   changes nothing (*runtime observation*, F4: totals equal after a second reconcile with duplicate
   events, [`evidence/s4-3-f1-f4.md`](evidence/s4-3-f1-f4.md)).
4. **Never replay a mutation.** An unknown outcome is resolved by listing with the attempt's ID,
   which the provider stores in the request's metadata (*decision*; source in §4).
5. **Consent happens in the payer's own wallet, outside your app.** Plan the screen for it: two
   tabs on a phone when the payer's node sits behind a front door (*runtime observation*,
   [`evidence/s4-3-d1.md`](evidence/s4-3-d1.md)).
6. **Verify node signatures if a front door is in the path.** The Elixir SDK (the only client run)
   accepted forged answers that a signature check refused; other plain clients were not run, and the signature is Dassie's own addition (*inference*) (*runtime observation*, [`evidence/s5-3-d7.md`](evidence/s5-3-d7.md)).
7. **Keep cross-asset payments small, and show the quote.** At the demo's converter inventory 25 USD
   paid and a single 50 USD payment failed; the wallet's consent shows only a total (*runtime
   observation*, [`evidence/s5-4-gate.md`](evidence/s5-4-gate.md), [`evidence/s5-1-d4.md`](evidence/s5-1-d4.md)).
8. **Persist the link between a receipt and its payer.** A replaced app found all the money but not
   whose it was (*runtime observation*, [`evidence/s6-1-d8.md`](evidence/s6-1-d8.md)).

## 2. The payment-provider interface the harness ended up needing

The contract `adapter/1` ([`notes/adapter-contract.md`](notes/adapter-contract.md)) as built in
`harness/orchestrator` and changed by the runs. Operations, in the provider-neutral names the
contract uses:

| Operation | Side | What it does on Dassie (Open Payments) | Required? |
|---|---|---|---|
| `getCapabilities` | — | static facts per wallet address: expiry limits, list scope, close, cancel, metadata room, how expiry is signalled, how the payer approves | yes |
| `createReceivingRequest` | receiving | an incoming payment with `incomingAmount`, `expiresAt`, `metadata: {attemptId}` under an incoming-payment grant the node gives without its owner | yes |
| `readReceivingRequest` | receiving | an authorised `GET` of the incoming payment: reconciliation's main operation | yes |
| `listReceivingRequests` | receiving | the client's own incoming payments, newest first, 100 at most per page; used to find a lost creation and unmatched receipts | needed for lost creations |
| `closeReceivingRequest` | receiving | `POST …/complete`, only for an attempt already failed | optional |
| `authorisePayment` | payer | takes a quote under a quote-only grant, then asks one interactive grant with a **debit limit**; returns the interaction URL **and the quote** | for apps that help a payer pay |
| `continueAuthorisation` | payer | verifies the finish redirect's hash, continues the grant | same |
| `submitPayment` | payer | re-reads the request, quotes, creates one outgoing payment | same |
| `readPayment` | payer | the outgoing payment's state, with the receiver's report for "sent" | same |
| `cancelAuthorisation` | payer | revokes the token and cancels the grant | optional |

**What the runs added to the contract as first written** (each *runtime observation* unless marked):

- **The quote and the limit asked for** in `authorisePayment`'s result (optional fields), so the
  screen can show the price and the rate before the payer approves. The wallet's consent page shows
  only "Up to XRP 63.57 in total …, fees and currency exchange included"
  ([`evidence/s5-1-d4.md`](evidence/s5-1-d4.md) H3; [`evidence/s5-1-harness-gaps.md`](evidence/s5-1-harness-gaps.md)).
- **"Sent" from the receiver's report**, since a successful payment's `sentAmount` stays below its
  `debitAmount` (STREAM's 1 % margin is in the debit) and Open Payments has no completed flag
  ([`evidence/s5-1-d4-balanced.md`](evidence/s5-1-d4-balanced.md), contract §6.4).
- **A way on after a failed or refused approval on the same attempt and request**: ask the wallet
  for what the request still expects, under a new authorisation. In the run 6.23 USD arrived, the
  payment failed, and the rest, 18.77 USD, was paid into the same request: one attempt, paid 25.00
  ([`evidence/s5-1-harness-gaps.md`](evidence/s5-1-harness-gaps.md) H2).
- **One submission per authorisation**: a second callback or a reload gets the payment already made.
  The phase 4 run reached the finish URL twice for one approval, and only one payment was made
  after the fix ([`evidence/s4-3-d2.md`](evidence/s4-3-d2.md), "Re-entry on the network").
- **Provider time from the HTTP `Date` header** of a list answer, never the adapter's own clock:
  Dassie sends one ([`evidence/s4-2-runs.md`](evidence/s4-2-runs.md)).

## 3. Identifiers and events

**Identifiers** (*decision*, contract §2):

| Identifier | Minted by | Where it lives | Purpose |
|---|---|---|---|
| `attemptId` | the orchestrator | the incoming payment's `metadata` (Dassie keeps up to 4096 bytes and returns it on every read and list, *source* `crates/dassie-payments/src/resources.rs`, `crates/dassie-node/src/http/open_payments/incoming.rs`) | finds a lost creation; tells a matched receipt from an unmatched one |
| receiving request URL | the provider | the attempt | the request's identity, and the **receipt's key** |
| `authorisationId` | the adapter | the adapter's session store; added to the finish URI | finds the session when the wallet sends the payer back |
| `requestId`, `eventId` | caller, adapter | messages and logs | logs only; correctness never depends on them |

All are opaque strings of letters, digits and `._:-`, at most 128 characters, never personal data.
Amounts are `{value, assetCode, assetScale}` with an integer `value` as a string; every Dassie amount
is at scale 9 (*source*, `spec/areas/ledger.md`, recorded in [`notes/ledger.md`](notes/ledger.md)).

**Events** (contract §8): `receivingRequest.observed`, `payer.consentRequired`,
`payer.authorisationChanged` (`approved`, `denied`, `lapsed`, `cancelled`), `payer.paymentChanged`
with a `payerOutcome` of `in_progress`, `sent`, `definite_failure` (failed **and** nothing sent) or
`unknown`. Delivery is at least once, in any order (*decision*). **Dassie pushes nothing**: it serves
no notification route, so observations come only from the adapter's own reads (*source*,
[`notes/payments.md`](notes/payments.md) "Routes"). Plan a reconciliation cadence. *Runtime
observation:* a 3-second cadence made 914 reads in 11 minutes of one stuck payment, and 2-second
quote polling drew 429s from a receiver ([`evidence/s5-1-harness-gaps.md`](evidence/s5-1-harness-gaps.md),
[`as-built/s6-1.md`](as-built/s6-1.md)).

## 4. The wallet authorisation contract

What a payer's approval is, on Dassie, as seen:

- **Every outgoing access needs the owner's consent**; incoming-payment and quote grants are given
  at once (*source*, `spec/areas/payments.md`, "The owner's consent").
- **The grant carries a debit limit only.** Dassie refuses a receive limit alone, and the SDK refuses
  debit and receive limits together; the adapter asks the quote's debit plus 10 % (*runtime
  observation*, [`evidence/s2-3-sdk-on-dassie.md`](evidence/s2-3-sdk-on-dassie.md), [`evidence/s4-2-runs.md`](evidence/s4-2-runs.md)).
  The limit is "a total, not renewed" in the wallet's own words (`s4-3-d2.md`).
- **A pending grant lapses after 10 minutes**, and one client may have at most 4 waiting for an owner
  (*source*, `crates/dassie-node/src/open_payments/auth.rs`, `PENDING_GRANT_LIFETIME_MS`,
  `MAX_PENDING_PER_CLIENT`).
- **Where the payer approves.** A node with a hostname shows its wallet at the interaction URL. A
  periphery node behind a front door does not: the front door shows a waiting page that polls the
  grant's signed state, and the owner approves in their node's own wallet on `localhost`, then
  returns by the wallet's "Back to …" link or the waiting page (*source*, `spec/areas/http.md`, front
  doors; *runtime observation*, [`evidence/s4-3-d1.md`](evidence/s4-3-d1.md), [`evidence/s5-3-d7.md`](evidence/s5-3-d7.md)).
  The front door can neither approve a grant nor reach the owner's side (*runtime observation*, `s5-3-d7.md`).
- **The finish redirect is verified** by its hash before the grant is continued; a callback must
  carry both `interact_ref` and `hash`, or neither (*decision*, `harness/orchestrator/README.md`).
- **A grant made for the whole amount does not pay a remainder** after a partial payment: the node
  refuses the quote, "the receiver does not accept that much" (*runtime observation*,
  [`evidence/s5-2-f3.md`](evidence/s5-2-f3.md)). The harness asks again for the remainder.
- **A late approval of an expired request pays nothing**; the request's expiry, not the consent,
  decides (*runtime observation*, F1 in `s4-3-f1-f4.md`; D3 in [`evidence/s5-4-gate.md`](evidence/s5-4-gate.md)).

**Known traps for a client** (*runtime observation*): a periphery payer at the pin signs as
`<node ID>.dassiepay.net`, so a receiver answers 401 unless the node names itself under its own front
door, which needs a dev-only patch here ([`evidence/s4-2b-periphery-names.md`](evidence/s4-2b-periphery-names.md));
a front door answers 421 when `Host` carries a port (`s5-3-d7.md`); Safari did not move on from the
front door's waiting page until its content security policy was fixed ([`patches/front-door-consent-csp.patch`](patches/front-door-consent-csp.patch)).

**The Elixir SDK** (`open_payments_elixir`): four interop findings were recorded against 1.0.0
(`s2-3-sdk-on-dassie.md`). In 1.0.1 a wallet address with a port is accepted with
`allow_wallet_address_port: true` (for development only) and the interaction hash verifies with
the default `:auto` encoding; both are **fixed**. The two limit rules above remain, and the adapter
works within them. No SDK fault was found in 1.0.1 (*runtime observation*, `s4-2-runs.md`).

## 5. Reconciliation semantics

From the money rules ([`notes/money-rules.md`](notes/money-rules.md) §4) and the contract (§4, §9);
the rules each have a property test and a planted fault that the test catches (`harness/orchestrator/test/`).

- **Read the receiving side.** A receipt is created or set only from an observation of the
  collector's request; payer events can permit, never force, ending an attempt that received
  nothing, and only with a fresh observation that confirms it (*decision*).
- **Receipts keyed by request URL, set to the observed level, never lowered.** A request may receive
  more than asked by a packet tolerance (*source*, `spec/areas/payments.md`, receiving).
- **Status, in this order:** gone (404) → `not_found`; completed, or received ≥ amount → `completed`;
  the provider considers it expired → `expired`; received > 0 → `receiving`; else `open`.
- **Expiry on the provider's clock only.** On Dassie an authorised read of an expired, uncompleted
  request carries no payment methods; that is the expiry signal (*source*, `crates/dassie-node/src/open_payments/spending.rs`,
  `fresh_credentials`; seen as expected in F1, `s4-3-f1-f4.md`). Never judge expiry by the app's clock.
- **A partial payment stays credited; the rest stays due.** F3: 4 credited once, 6 left, the
  remainder paid into a new request, 10.00 in all (*runtime observation*, `s5-2-f3.md`).
- **One active attempt per obligation (per leg in a split).** A split is independent legs, each
  with its own attempt and consent (*runtime observation*, D3 in `s5-4-gate.md`).
- **Unmatched receipts.** A receipt whose `attemptId` is absent or unknown counts toward the
  collection that owns the wallet, unmatched, for a person to match. With the grants a client gets
  without the owner, the list shows only requests this client created; seeing others needs
  `list-all`, which needs the owner's consent (*source*, `spec/areas/payments.md`).
- **After a restart** the harness's in-memory store found every receipt again by listing, but not
  whose it was (*runtime observation*, `s6-1-d8.md`). An orchestrator needs durable attempt records,
  or a matching rule from `attemptId` to obligation that survives the app.
- **Retention.** A request that received nothing is deleted seven days after it ended; one that
  received anything is kept (*source*, `crates/dassie-node/src/store/payments.rs`, `UNPAID_RETENTION_MS`).

## 6. Facts about the network an orchestrator must design around

| Fact | Label, evidence |
|---|---|
| A cross-asset payment's quote is one figure: the debit for the receive amount. The rate depends on the converting node's inventory: +0.26 % over spot from a balanced start with default charges, about 11–12 % from an unbalanced one, 5 × spot from a drained one | runtime observation, `s5-4-gate.md`, `s5-1-d4-balanced.md`, `s5-1-d4.md`, [`evidence/s5-1-f5.md`](evidence/s5-1-f5.md) |
| A payment that cannot complete ends at the payer node's 10-minute deadline, having delivered part | runtime observation, `s5-4-gate.md` |
| While the payer's only uplink is down, every new quote is refused, before any money moves; a payment in flight stays `sending` and resumes | runtime observation, [`evidence/s6-1-d9-f2.md`](evidence/s6-1-d9-f2.md) |
| When a front door's domain changes, every stored URL (wallet addresses, incoming payments, continuation URIs) stops working; grants, tokens and money on the nodes survive under the new name | runtime observation, `s6-1-d8.md` |
| A node restored from its phrase read its identity and balances again but lost its grants and payments, and could not pay through its former peers (they re-send a settlement the restored node refuses; reproduced at the unpatched pin), though it could still withdraw to its ledger account, and a copy of its data restored everything | runtime observation and source, [`evidence/s6-1-f6.md`](evidence/s6-1-f6.md), [`evidence/s15dec-issue4-proof.md`](evidence/s15dec-issue4-proof.md) |
| A front door sees every request and answer in the clear, the incoming payment's STREAM secret included; an operator that also runs a node on the payment's path could keep incoming payments for a client that does not check the node's signature | source, `spec/areas/http.md` "What it sees", `spec/designs/periphery.md` "What clients that do not check trust"; not run |
| Node signatures (RFC 9421, tag `dassie`) on every answer can be checked independently | runtime observation, `s5-3-d7.md`; [`harness/s5-3-front-door/verify.ts`](harness/s5-3-front-door/verify.ts) |

## 7. Open questions

1. **Quote the remainder or the approved amount?** Should an approval made for the whole request be
   usable for what is still due after a partial payment? It would change what an approval
   authorises (`harness/OPEN_QUESTIONS.md`, Q13; `s5-2-f3.md`).
2. **`closed_early` as complete or expired?** A request completed with less than asked (by its owner,
   or by a Dassie node making room) maps to a complete attempt with what arrived credited; whether to
   show it as expired instead is open (contract §11, G2).
3. **How denial and lapse look on Dassie's continuation** were not provoked on a real node; the
   mapping is untested (contract §11, G5).
4. **Durable matching after a restart:** where the attempt records live, and who may match an
   unmatched receipt (`s6-1-d8.md`).
5. **Cross-asset sizing:** how an app learns the largest payment a converter will carry, since the
   quote does not price the payment's own effect on the curve (`s5-4-gate.md`).
6. **Signature checking** as a requirement on every client the orchestrator uses, where a front door
   sits on the path (`s5-3-d7.md`).
7. **Custody and regulation** of each role, in particular hosting a node for someone else: seventeen
   questions, none answered as law ([`notes/custody-questions.md`](notes/custody-questions.md)).

## 8. Non-goals

This project built none of: OCC identity, membership, permissions or federation; a payments module
for OCC; real money, real users, or any production system; a hosted node for a third party; message
delivery (reminders are recorded, never sent); a payer's own app (payers approve in their node's
wallet); routing or liquidity management beyond what a Dassie node does by itself.

## 9. Rafiki and Dassie

A planned connection between Rafiki and Dassie has been talked about; it is **not in Dassie's spec
at the pin** (*source*, [`notes/peer-protocol.md`](notes/peer-protocol.md)), and nothing of it was run.
Both serve Open Payments, and Dassie pins its behaviour against the reference client (*source*,
`spec/areas/payments.md`), so the same Open Payments adapter would reach Rafiki wallets and Dassie
nodes (*inference*; only Dassie nodes were run here).

## 10. Where to look

| For | File |
|---|---|
| The contract, schema and examples | [`notes/adapter-contract.md`](notes/adapter-contract.md), [`notes/adapter-contract.schema.json`](notes/adapter-contract.schema.json), [`notes/adapter-contract-examples/`](notes/adapter-contract-examples/) |
| The money rules and their tests | [`notes/money-rules.md`](notes/money-rules.md), `harness/orchestrator/` |
| The adapter on the Elixir SDK | `harness/orchestrator/lib/orchestrator/provider/open_payments.ex`, [`harness/orchestrator/README.md`](harness/orchestrator/README.md) |
| Fixtures | [`fixtures/`](fixtures/), [`notes/fixtures.md`](notes/fixtures.md) |
| Custody by role | [`notes/keys-and-custody.md`](notes/keys-and-custody.md) |
| What was run, and how often | [`notes/capabilities.md`](notes/capabilities.md), [`evidence/s6-2-final-gate.md`](evidence/s6-2-final-gate.md) |
| The full report | [`report.md`](report.md) |
