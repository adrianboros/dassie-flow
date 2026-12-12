# Adapter contract: what a payment provider adapter must do

The orchestrator described in [money-rules.md](money-rules.md) never talks to a payment provider
directly. It talks to an **adapter**, and this note is the contract every adapter follows: the
harness's Open Payments adapter, its mock, and any adapter written later in any language. It
covers creating a receiving request, checking its status, authorising an outgoing payment, and
cancelling where the provider supports it; for each operation, its inputs, results, errors and
events, and which attempt transition of `money-rules.md` each one triggers.

The machine-readable half is [adapter-contract.schema.json](adapter-contract.schema.json) (JSON
Schema, draft 2020-12). Worked examples sit in
[adapter-contract-examples/](adapter-contract-examples/) and validate against it (§10).

**Labels.** As in `money-rules.md`: *source* (Dassie code or spec at the pinned revision in
`README.md`, by path; or the Open Payments Elixir SDK's public README, named as such),
*inference*, *untested* (an inference waiting for a run), and *decision* (a design choice made in
this contract, open to challenge; not a fact about Dassie). Nothing here was run against a node.
Paths under `crates/` are in the Dassie repository.

## 1. What the adapter is for

- The adapter turns a provider's protocol into a small set of operations whose answers the
  money rules can act on, and nothing else. It holds no money rules: it never decides whether an
  obligation is paid, never sums receipts, never decides that an attempt has failed (*decision*).
- It reports facts in one shape, the **observation** (§4), whatever the provider. The
  orchestrator applies observations; it never parses provider responses (*decision*).
- Nothing reported from the paying side credits anything. Payer-side results and events are
  diagnostics, with one use in the state machine: they allow, never force, ending an attempt that
  has received nothing (*decision*, following `money-rules.md` §4).
- For Dassie the provider protocol is Open Payments: a node serves wallet addresses, a GNAP
  authorization server and a resource server, and is pinned against the reference client
  (*source:* `spec/areas/payments.md`, introduction; summarised in [payments.md](payments.md)).

## 2. Messages

Every exchange across the adapter boundary is one of four messages. The JSON form in the schema
is normative for anything that is stored, logged or sent between processes (the mock adapter's
output, an event log, a test fixture). Inside one program an implementation may use its
language's own types, provided they convert to and from this JSON without loss (*decision*).

| Message | Carries | Schema `$defs` |
|---|---|---|
| **request** | `operation`, a caller-chosen `requestId`, and `input` | `Request`, `Input.<operation>` |
| **result** | the same `operation` and `requestId`, and `output` | `Result`, `Output.<operation>` |
| **error** | the same `operation` and `requestId`, and `error` (§7) | `Error` |
| **event** | an `eventId`, an `event` type, `occurredAt`, and `data` (§8) | `Event` |

Every message carries `"contract": "adapter/1"`. A change that would make a valid message invalid,
or change what a field means, is a new version (*decision*).

**In a programming language** an operation is a call that takes the input and returns either the
result's output or the error (an Elixir `{:ok, output} | {:error, error}`, a TypeScript
discriminated union, a Rust `Result`); events reach the orchestrator through a callback, a
queue or a stream. The request and result envelopes then exist only when messages are stored or
sent (*decision*).

**Common types** (*decision* except where a source is named):

- **Amount:** `{value, assetCode, assetScale}`, the Open Payments amount: `value` an integer count
  of the asset's smallest unit as a decimal string, never a decimal fraction. On a Dassie node every
  amount is an unsigned integer at scale 9 (*source:* `spec/areas/ledger.md#ledgers-and-amounts`,
  as recorded in `notes/ledger.md`);
  the DSUSD wallet address of the demo network reports `USD` at scale 9 (*runtime observation,*
  `notes/demo-network.md`).
- **Identifiers** (`attemptId`, `requestId`, `authorisationId`, `eventId`): opaque strings of
  letters, digits and `._:-`, at most 128 characters. Never personal data. `attemptId` is the
  orchestrator's attempt identity; `authorisationId` is minted by the adapter.
- **Timestamps:** RFC 3339. `expiresAt` and `createdAt` are the provider's; `observedAt` is the
  adapter's own clock and is diagnostic only (§4).
- **URLs:** absolute `http`/`https`. The URL of a receiving request is its identity: it names the
  incoming payment and, through its host and path, where it lives (*source:* Open Payments
  resource URLs, `notes/payments.md#what-a-node-serves`).

## 3. Capabilities

`getCapabilities` (input: a `walletAddress`) returns what this adapter can do against that
provider. The orchestrator reads it once per collector wallet when a collection opens and refuses
to open a collection whose adapter lacks `create` and `read` (*decision*; both are mandatory, so
they are not flags).

| Field | Meaning | Dassie at the pin | Label |
|---|---|---|---|
| `maxExpirySeconds` | longest expiry a client may ask for | 604800 (7 days) | source: `crates/dassie-node/src/engine/core/incoming.rs`, `IncomingPolicy::DEFAULT` |
| `defaultExpirySeconds` | expiry when none is named | 86400 (24 hours) | source: same |
| `list` | which receiving requests `listReceivingRequests` sees: `none`, `own` (created by this client), `all` | `own` with an incoming-payment grant that has `list`; `all` only with `list-all`, which needs the owner's consent | source: `crates/dassie-node/src/http/open_payments/incoming.rs` (`list`, `check_scope`); `spec/areas/payments.md#the-owners-consent` |
| `close` | `closeReceivingRequest` is supported | true (`POST /incoming-payments/{id}/complete`) | source: `incoming.rs` (`complete`) |
| `cancelAuthorisation` | `cancelAuthorisation` is supported | true (`DELETE /gnap/continue/{id}`) | source: `notes/payments.md#routes` |
| `metadataMaxBytes` | room for the request's metadata, where `attemptId` is kept | 4096 | source: `crates/dassie-payments/src/resources.rs`, `MAX_METADATA_BYTES` |
| `expirySignal` | how the adapter learns that the *provider* considers a request expired (§4) | `provider_signal` | source and inference, §4 |
| `payerApproval` | `redirect` (an interaction URL) or `wallet_only` (the payer approves in their own wallet, outside the protocol) | `redirect` for a node with a hostname; a front door serves it for one without | source: `spec/areas/payments.md#the-owners-consent` |

Example: `01-get-capabilities.*.json`.

## 4. The observation

An **observation** is what the provider reported about one receiving request at one moment. It is
the only message that moves an attempt or a receipt. Fields: `url`, `status`, `observedAt`, and
unless the status is `not_found`: `walletAddress`, `attemptId` (read back from the request's
metadata, or `null`), `incomingAmount`, `receivedAmount`, `completed`, `completion`, `expiresAt`,
`createdAt`, `expiryBasis`, `source` (which operation produced it).

### How the adapter derives `status`

The adapter applies these rules in order; the first that holds gives the status (*decision*,
resting on the sources named):

| # | Rule | Status |
|---|---|---|
| 1 | The provider answers that the request does not exist (HTTP 404) | `not_found` |
| 2 | `completed` is true, or `incomingAmount` is set and `receivedAmount ≥ incomingAmount` | `completed` |
| 3 | The provider considers it expired (below) | `expired` |
| 4 | `receivedAmount > 0` | `receiving` |
| 5 | otherwise | `open` |

`completion` says why a `completed` request is completed: `reached_amount` (received reached the
amount) or `closed_early` (completed with less: by this client, by the wallet's owner, or by the
provider). It is `null` for every other status.

**Facts behind the rules:**

- A Dassie incoming payment completes when what it received reaches its amount, never short, or
  when the owner or a client completes it; `receivedAmount` is cumulative and may exceed the amount
  by a packet tolerance (*source:* `spec/areas/payments.md#receiving`; `notes/payments.md`).
- A node closes the oldest unpaid client-created incoming payment to make room when its clients'
  share (4,096) is full: completed as of now, received zero (*source:* `incoming.rs` `make_room`,
  `close_incoming`, as recorded in `notes/payments.md`). Rule 2 reports it as `completed`,
  `closed_early`.
- Dassie reports no `expired` field. Its resource has `completed`, `expiresAt` and `methods`
  (*source:* `crates/dassie-node/src/http/open_payments/incoming.rs`, `resource`, `with_methods`).
  An authorised read returns payment methods (fresh STREAM credentials) only while the payment is
  open, and *open* is `completed_at_ms is none and now < expires_at_ms` on the **node's** clock
  (*source:* `crates/dassie-node/src/open_payments/spending.rs` lines 229–242, `fresh_credentials`;
  `crates/dassie-node/src/store/payments.rs` lines 131–133, `is_open`). So on Dassie, **a read that
  shows `completed: false` and no payment method means the node considers it expired**
  (*inference* from those two sources; *untested*). That is `expiryBasis: "provider_signal"`.
- A list answer carries no methods (*source:* `incoming.rs` `list` uses `resource`, not
  `with_methods`), so it gives no expiry signal. An adapter may then compare `expiresAt` with the
  provider's clock as its HTTP `Date` header gives it: `expiryBasis: "provider_clock"`. Whether a
  Dassie node sends a `Date` header is *untested* (nothing in its HTTP code sets one; an HTTP server
  library may add it). With neither, `expiryBasis` is `none` and rule 3 never applies: the
  observation says `open` or `receiving`, and the orchestrator learns of expiry from a later read.
- **The adapter never judges expiry by its own clock, nor by the orchestrator's** (*decision*, the
  same rule as `money-rules.md` §4, "Expiry on the orchestrator's clock is provisional"). The
  schema refuses an `expired` observation whose `expiryBasis` is `none`.
- An incoming payment that received nothing is deleted seven days after it completed, closed or
  expired; one that received anything is kept (*source:* `crates/dassie-node/src/store/payments.rs`,
  `UNPAID_RETENTION_MS`). So `not_found` for a request this client created means: it expired or
  closed unpaid at least a week ago (*inference*), or the URL is wrong.

### Reading the same thing twice

Observations are **levels, not increments**: an observation's `receivedAmount` is the total so far,
never what arrived since the last one (*source:* cumulative `receivedAmount`, above). The adapter
may deliver the same observation any number of times, as a result and as an event, in any order;
the orchestrator applies each by setting the receipt for that `url` to the value, ignoring a value
lower than the one it holds (`money-rules.md` P1, P2, P21). The adapter does no deduplication that
correctness depends on (*decision*).

## 5. Receiving-side operations

### 5.1 `createReceivingRequest`

Creates an incoming payment on the collector's wallet address for one attempt.

- **Input:** `attemptId`; `walletAddress` (the collector's, fixed when the collection opened);
  `incomingAmount` (positive, in the wallet address's asset: the attempt's requested amount);
  `expiresAt`.
- **What the adapter does** (*decision* for the behaviour; *source* for the calls): if it holds
  no incoming-payment grant for the wallet address, request one (`create`, `read`, `list`,
  `complete`, which a Dassie node approves at once with no owner involved: *source*
  `spec/areas/payments.md#the-owners-consent`); then `POST /incoming-payments` with
  `walletAddress`, `incomingAmount`, `expiresAt` and `metadata: {"attemptId": …}`. The metadata is
  how a lost answer is found again (§5.3); Dassie stores it and returns it on every read and list
  (*source:* `incoming.rs`, `new_incoming`, `resource`). The adapter never replays the call on its
  own (*decision*; the SDK README says the same of the SDK: "The SDK returns the error without
  automatically replaying the request").
- **Checks before sending** (*decision*): `expiresAt` must be in the future and at most
  `maxExpirySeconds` from now, else `expiry_out_of_range`; the amount's asset must be the wallet
  address's, else `invalid_input`. The node checks the expiry again on its own clock and refuses
  one more than 7 days away (*source:* `incoming.rs` `create_incoming_payment`, lines 449–460), so
  an orchestrator whose clock is behind the node's can still be refused: asking for 6 days at most
  leaves a margin (*decision*, a recommendation to the orchestrator).
- **Result:** an observation with `status: "open"`, `source: "create"`, and the request's `url`.
- **Errors:** `invalid_input`, `expiry_out_of_range`, `wallet_address_unknown`, `access_denied`,
  `rate_limited` (HTTP 429: the node's per-client creation limit, or its client share full with no
  unpaid payment to close; both are refused before anything is created, *source:*
  `incoming.rs` `create` and `engine_error`), all with `outcome: "none"`. `transport`, `protocol`,
  `unavailable`, `provider_internal` with `outcome: "unknown"`: the request may exist.
- **Attempt transitions:** result → `created → open` (the URL is stored on the attempt). Error with
  `outcome: "none"` → `created → failed`. Error with `outcome: "unknown"` → the attempt stays
  `created` until §5.3 resolves it.
- Examples: `02-create.*`, `03-create.error-rate-limited.json`,
  `04-create.error-outcome-unknown.json`, `14-create.request.remainder.json`.

### 5.2 `readReceivingRequest`

Reads one incoming payment by URL. This is reconciliation's main operation.

- **Input:** `url`; optionally `attemptId`, for logging only.
- **What the adapter does:** an authorised `GET` on the URL with its incoming-payment grant, so
  that the answer carries `completed`, `expiresAt` and the methods that signal expiry (§4). An
  unauthorised read of a Dassie incoming payment shows only `receivedAmount` (*source:*
  `incoming.rs` `get`, `PublicIncomingPayment`), which is not enough to derive a status
  (*inference*).
- **Result:** an observation of any status, `not_found` included: "it is gone" is an answer, not
  a failure (*decision*).
- **Errors:** `access_denied` (Dassie: a grant whose `read` reaches only its own client's payments,
  reading another's, HTTP 403; *source:* `incoming.rs` `check_scope`), `rate_limited`,
  `unavailable`, `transport`, `protocol`, `provider_internal`; all `outcome: "none"`, since a read
  changes nothing. An error moves nothing: the attempt keeps its state and the read is tried again
  later (*decision*).
- **Attempt transitions:** by status, as §9 lists. A read of an attempt that is already terminal
  still updates its receipt and never its state (`money-rules.md` P6).
- **Cost of a read** (*inference*): each authorised Dassie read hands out fresh STREAM credentials
  (*source:* `spec/areas/payments.md#receiving`), and a payment takes at most 32 connections,
  where an idle one that paid less than dust gives way to a new payer (*source:*
  `MAX_CONNECTIONS_PER_PAYMENT`). Frequent reads should therefore not lock a payer out, but the
  reconciliation cadence should not be tighter than it needs to be (*untested*).
- Examples: `10-read.*`, `13-read.result.expired-with-partial.json`,
  `15-read.result.completed.json`, `20-read.result.not-found.json`,
  `22-read.error.access-denied.json`.

### 5.3 `listReceivingRequests` (capability `list`)

Lists incoming payments on a wallet address, newest first, a page at a time.

- **Input:** `walletAddress`; optional `attemptId` (the adapter returns only items whose metadata
  carries it, paging through the provider's list itself); `cursor`; `limit` (1–100; Dassie's
  most per page is 100, default 20: *source* `resources.rs`, `MAX_PAGE_ITEMS`, `DEFAULT_PAGE_ITEMS`).
- **Result:** `scope` (`own` or `all`, what the provider let this client see), `items` (observations
  with `source: "list"`), `nextCursor` (or `null`), and `providerTime`: the provider's own clock at
  the moment it answered, or `null` (or absent) when the provider gives none. On Dassie the
  adapter takes it from the HTTP `Date` header of the list response; it is **never** the adapter's
  own clock (*decision*). Whether a Dassie node sends that header is *untested*: the node serves
  HTTP with hyper's HTTP/1 server builder and does not switch its date header off (*source:*
  `crates/dassie-node/src/http/mod.rs` line 174, `http1::Builder::new()`; no `auto_date_header` call
  anywhere in `crates/`), and hyper's HTTP/1 server adds a `Date` header by default (*inference*
  about the library, not checked against its source here). A front door between the adapter and
  the node may set its own `Date`; that is still a clock on the provider's side, not the
  orchestrator's, but it is the front door's (*inference*).
- **Errors:** as for a read, plus `unsupported` when the capability is `none`.
- **Uses and transitions:**
  1. **Resolving a lost creation** (after §5.1 returned `outcome: "unknown"`): list with the
     attempt's `attemptId`. One item → `created → open`, with that item's URL. More than one cannot
     happen if the adapter never replays (*inference*); if it does, the orchestrator keeps the
     newest and records the others as unmatched (*decision*). **No item** → see §11, G1: the list
     is judged by its `providerTime`; a result without one resolves nothing and the attempt stays
     `created` (*decision*).
  2. **Unmatched receipts** (`money-rules.md` P19): items whose `attemptId` is `null` or names no
     attempt of the orchestrator are unmatched receipts of the collection that owns the wallet
     address. With `scope: "own"` only requests this client created are visible, so P19 is weakened
     to them; seeing others needs `list-all`, which on Dassie needs the owner's consent (*source:*
     `spec/areas/payments.md#the-owners-consent`).
  3. Any item is an observation and may move its attempt as a read would.
- Examples: `05-list-by-attempt.*`, `21-list.result.unmatched.json`.

### 5.4 `closeReceivingRequest` (capability `close`)

Stops a request from taking more money: Open Payments' *complete*.

- **Input:** `url`; optionally `attemptId`.
- **What the adapter does:** `POST {url}/complete`. Completing an already completed Dassie payment
  returns it unchanged; completing an expired one is refused with HTTP 400, "the incoming payment
  has expired" (*source:* `crates/dassie-node/src/engine/core/incoming.rs` lines 596–607;
  `incoming.rs` `engine_error`). On that refusal the adapter reads the request and returns the
  read's observation (*decision*), so a close always ends in an observation.
- **Result:** an observation with status `completed` (with `completion` `reached_amount` or
  `closed_early`) or `expired`.
- **Errors:** `not_found` (the request is gone), `access_denied`, `unsupported`, `rate_limited`
  with `outcome: "none"`; `transport`, `protocol`, `unavailable`, `provider_internal` with
  `outcome: "unknown"`, resolved by a read.
- **When the orchestrator calls it** (*decision*): only for an attempt it has already ended as
  `failed`, so that no packet can arrive after the attempt was given up. It never closes an active
  attempt: by rule 2, closing one would make it `complete` with nothing received (§11, G2).
  Completing accepts whatever was received; it is not an instruction to collect the rest (the SDK
  README says the same).
- Examples: `19-close.*`.

## 6. Payer-side operations

These drive a payer's own wallet when the orchestrator, or a harness acting for a synthetic payer,
helps a payer pay. A payer may equally pay the receiving request from any wallet without any of
these; then there are no payer events, and the attempt is moved only by observations (*decision*).

### 6.1 `authorisePayment`

- **Input:** `attemptId`; `payerWalletAddress`; `receivingRequestUrl` (the attempt's URL);
  `receiveAmount` (what the collector should receive: at most what the request still expects);
  optional `finishUri` (where the payer's wallet sends the browser back after consent).
- **What the adapter does:** discover the payer's wallet address, then request one interactive
  GNAP grant for `quote` `create` and `outgoing-payment` `create`, `read`, limited to this receiver
  and receive amount, with a `redirect` start and, if `finishUri` is given, a redirect finish with
  a fresh client nonce. This is the SDK README's staged payment example (*source:* SDK README,
  "Staged payment example"). On Dassie any outgoing-payment access needs the owner's consent, and
  a grant waiting for it lapses after 10 minutes (*source:* `spec/areas/payments.md#the-owners-consent`;
  `crates/dassie-node/src/open_payments/auth.rs`, `PENDING_GRANT_LIFETIME_MS`). The adapter keeps
  the grant, nonce and continuation under the `authorisationId` it mints.
- **Result:** `authorisationId` and `status`: `consent_required` with `interactionUrl` (and
  `consentExpiresAt` when the provider's policy is known: on Dassie, 10 minutes after the request,
  *source* above), or `approved` if the provider issued a token at once. Optional, from the
  quote taken before the grant: `quote` (`debitAmount` in the payer's asset, `receiveAmount` in the
  collector's) and `debitLimit` (what the grant asks to let the payment debit), so a screen can
  show the price and the rate before the payer approves. Diagnostic; they move no money
  (*decision*, after the run in `../evidence/s5-1-d4.md`, H3: the wallet's consent shows only a
  total).
- **Events:** `payer.consentRequired` with the same URL.
- **Errors:** `wallet_address_unknown`, `invalid_input`, `access_denied`, `rate_limited` (Dassie
  lets one client have at most 4 grants waiting for an owner; *source:* `auth.rs`
  `MAX_PENDING_PER_CLIENT`), all `outcome: "none"`; `transport` and the like with
  `outcome: "unknown"` (a grant may be waiting; it lapses by itself).
- **Attempt transitions:** none.
- Examples: `06-authorise.*`, `07-event.consent-required.json`.

### 6.2 `continueAuthorisation`

- **Input:** `authorisationId`; `interactRef` and `hash` together, from the finish redirect, or
  neither (then the adapter polls the continuation, honouring the provider's `wait`).
- **What the adapter does:** verify the interaction hash against the stored nonces and grant
  endpoint, then continue the grant (*source:* SDK README, "Resume after a verified callback").
  A failed hash check is `invalid_input` and continues nothing.
- **Result:** `approved`, or `pending` with `retryAfterSeconds`.
- **Errors:** `consent_denied`, `consent_lapsed` (`outcome: "none"`). How a Dassie node answers a
  continuation after a denial or after the 10 minutes is *untested*; the adapter maps whatever it
  is onto these two codes.
- **Events:** `payer.authorisationChanged` with `approved`, `denied` or `lapsed`.
- **Attempt transitions:** `denied` and `lapsed` *permit* `open → failed` (§9).
- Examples: `08-continue.*`, `16-event.authorisation-lapsed.json`,
  `17-continue.error.consent-denied.json`.

### 6.3 `submitPayment`

- **Input:** `authorisationId`; optional `maxDebitAmount`.
- **What the adapter does:** read the receiving request afresh (Dassie hands out credentials for one
  payment only: *source* `spec/areas/payments.md#outgoing-payments`), create a quote for it, refuse
  with `quote_exceeds_limit` if the quote's debit amount exceeds `maxDebitAmount`, else create one
  outgoing payment from the quote. A Dassie quote is payable for 5 minutes (*source:*
  `crates/dassie-node/src/open_payments/spending.rs`, `QUOTE_LIFETIME_MS`); the two calls follow
  each other at once (*decision*).
- **Result:** the outgoing payment, `state: "sending"` in the usual case.
- **Errors:** `quote_exceeds_limit`, `consent_lapsed` (token gone), `access_denied`,
  `rate_limited`, `outcome: "none"`; `transport` and the like with `outcome: "unknown"`. On an
  unknown outcome the orchestrator does **not** submit again: whether money moved is learned on
  the receiving side (*decision*; the SDK README: "A successful outgoing creation is not proof of
  completed settlement").
- **Events:** `payer.paymentChanged`.
- **Attempt transitions:** none.
- Examples: `09-submit.*`.

### 6.4 `readPayment`

- **Input:** `url` of the outgoing payment, `authorisationId` (whose token reads it).
- **Result:** the outgoing payment with `state`: `failed` when the provider reports it failed;
  `sent` when not failed and either `sentAmount` has reached `debitAmount`, or something was sent
  and its receiver (the incoming payment, read with the adapter's own grant for that wallet
  address) reports it reached its amount; otherwise `sending`. A Dassie outgoing payment never
  debits more than its debit amount and ends only with no packet in flight, so what it reports as
  sent at the end is final (*source:* `spec/areas/payments.md#outgoing-payments`).
  *Runtime observation* (`../evidence/s5-1-d4-balanced.md`, D4-P): a finished, successful Dassie
  payment reports `failed: false` and a `sentAmount` **below** its `debitAmount` (50.130 of
  50.509 XRP), since the debit is the quote with STREAM's 1 % margin, and Open Payments carries no
  completed flag; with the first rule alone it stayed `sending` for ever. Hence the receiver's
  report. The state is diagnostic and moves no money; `payerOutcome` follows it (§8).
- **Events:** `payer.paymentChanged`, with `payerOutcome` (§8).
- **Attempt transitions:** a `definite_failure` permits `open → failed` (§9). Nothing else.

### 6.5 `cancelAuthorisation` (capability `cancelAuthorisation`)

- **Input:** `authorisationId`. Revokes the token and cancels the grant (*source:* SDK README,
  `Token.revoke`, `Grant.cancel`; Dassie serves both, `notes/payments.md#routes`).
- **Result:** `cancelled: true`. **Event:** `payer.authorisationChanged` with `cancelled`.
- **Attempt transitions:** a cancellation the orchestrator did not itself ask for permits
  `open → failed` like a denial; one it asked for follows a decision already taken.
- Example: `23-cancel-authorisation.result.json`.

## 7. Errors

An error carries `code`, `outcome`, `retriable`, `message`, and when there was an HTTP answer,
`httpStatus` and the provider's own `providerCode`. **`outcome` is the field the money rules read**
(*decision*):

- `none`: the provider changed nothing. Always the case for `getCapabilities`, the reads and the
  list; the schema enforces it.
- `unknown`: a mutation may have taken effect. Only `transport`, `protocol`, `unavailable` and
  `provider_internal` may say so. The orchestrator then resolves by a read or list before deciding
  anything, and never by repeating the mutation (*decision*, following the SDK README: "A timeout
  or invalid success response after a mutation can leave its outcome unknown").

| Code | Meaning | Typical source on Dassie | `outcome` | `retriable` |
|---|---|---|---|---|
| `invalid_input` | the input broke a rule (amount not in the wallet's asset, zero amount, metadata too large, bad hash) | checked by the adapter, or HTTP 400 | none | false |
| `expiry_out_of_range` | `expiresAt` in the past or beyond `maxExpirySeconds` | checked by the adapter; the node answers 400 | none | false |
| `wallet_address_unknown` | the wallet address does not resolve or is not the provider's | 404 on discovery; 400 "not one of this node"; 421 for a name the node does not serve (*source:* `notes/payments.md`) | none | false |
| `access_denied` | no grant, or a grant that does not reach this resource | 401, 403 | none | false |
| `rate_limited` | the provider refused for load | 429 | none | true |
| `unavailable` | the provider is not ready | 503 "the node is not ready" (*source:* `crates/dassie-node/src/open_payments/auth.rs`, `OpError::unavailable`) | none for reads; unknown for mutations | true |
| `not_found` | the named resource does not exist (any operation but a read, which returns `not_found` as a status) | 404 | none | false |
| `consent_denied` | the payer declined | continuation answer (*untested*) | none | false |
| `consent_lapsed` | consent was not given in time, or the token is gone | continuation answer (*untested*) | none | false |
| `quote_exceeds_limit` | the quote debits more than `maxDebitAmount` | checked by the adapter | none | false |
| `unsupported` | the capability is missing | checked by the adapter | none | false |
| `transport` | no complete answer (timeout, connection lost) | | none for reads; unknown for mutations | true for reads |
| `protocol` | an answer the adapter cannot interpret | | as `transport` | false |
| `provider_internal` | the provider failed | 500 | as `transport` | false |

**From the Elixir SDK's error kinds** (*source:* SDK README, "Handling results and errors"; the
mapping is a *decision*): `:configuration`, `:validation`, `:signing` happen before sending →
`invalid_input` (or `access_denied` for a key problem), `outcome: "none"`; `:transport` →
`transport`; `:http` → by status, as the table; `:decoding` → `protocol`.

A Dassie node signs every answer, errors included (*source:* `spec/areas/payments.md#signed-responses`).
An adapter that checks the signature can tell a node's own refusal from a front door's or a
proxy's; this contract does not require it (*decision*).

## 8. Events

- **Types:** `receivingRequest.observed` (`data.observation`); `payer.consentRequired`;
  `payer.authorisationChanged` (`approved`, `denied`, `lapsed`, `cancelled`); `payer.paymentChanged`
  (`outgoingPayment` and `payerOutcome`).
- **`payerOutcome`:** `in_progress` (sending), `sent`, `definite_failure` (the provider reports the
  payment failed **and** its `sentAmount` is zero; the schema enforces both), `unknown` (anything
  else, a failure after something was sent included: the receiving side decides). *Decision.*
- **Delivery** (*decision*): at least once, in any order. A redelivery keeps its `eventId`; two
  emissions of the same fact may have different ones. The orchestrator must be correct with
  duplicates, reordering and loss, which it is if it treats observations as levels (§4) and payer
  events as permissions, never as credits. `eventId` serves logs, not correctness.
- **Where observations come from:** an observation reaches the orchestrator as the result of a
  call it made or as a `receivingRequest.observed` event, and is applied the same way either way.
  Dassie serves no Open Payments route for pushing notifications (*source:* the route table in
  `notes/payments.md#routes` has none), so an adapter for Dassie produces observation events only
  from its own reads (*inference*). A provider that pushes is fine: a push is an event, and the
  orchestrator keeps reading anyway (*decision*).
- **As a log:** one message per line (JSON lines) is a complete record of an adapter's traffic,
  replayable into the orchestrator (*decision*).
- Examples: `07`, `11` (the same event twice: F4), `12`, `16`, `18`.

## 9. Every attempt transition, and what triggers it

The attempt states and transitions are `money-rules.md` §4's. "Observation" means an observation
for the attempt's URL from any source: a create, read, list or close result, or an observed event.

| Transition (money-rules §4) | Triggered by | Example |
|---|---|---|
| `created → open` | `createReceivingRequest` **result** (stores the URL); or, after an unknown outcome, a `listReceivingRequests` **result** with one item carrying the `attemptId` | `02-create.result.json`, `05-list-by-attempt.result.json` |
| `created → failed` | `createReceivingRequest` **error** with `outcome: "none"` (any code: "creation refused") | `03-create.error-rate-limited.json` |
| `open → receiving` | observation with `status: "receiving"` | `10-read.result.receiving.json`, `11-event.observed.receiving.json` |
| `open → complete`, `receiving → complete` | observation with `status: "completed"` | `15-read.result.completed.json` |
| `open → expired`, `receiving → expired` | observation with `status: "expired"` or `"not_found"` | `13-read.result.expired-with-partial.json`, `20-read.result.not-found.json` |
| `open → failed` | the orchestrator's choice, permitted only by a payer **event** or **error** that is definite with nothing sent (`payer.authorisationChanged` `denied`, `lapsed` or an unrequested `cancelled`; `continueAuthorisation` error `consent_denied` or `consent_lapsed`; `payer.paymentChanged` with `payerOutcome: "definite_failure"`) **and** a fresh observation with `status: "open"` taken after it | `16`, `17`, `18-event.payment-changed.definite-failure.json` |

Rules that go with the table (*decision* unless noted):

- **Payer events never move an attempt alone.** `open → failed` needs the confirming observation:
  a sender can believe it failed while the receiver was paid (`money-rules.md` §4, *inference*
  there). If the confirming read shows `receiving` or `completed`, that observation's transition
  applies instead.
- **A `receiving` attempt is never failed** (`money-rules.md` §4): nothing in this contract permits
  it. A `payerOutcome` of `unknown`, such as a failure after a partial (`12-…`), moves nothing.
- **After `open → failed`** the orchestrator closes the request if it can (§5.4) and cancels the
  authorisation (§6.5). An observation of that request later still updates its receipt; the
  attempt stays `failed` (`money-rules.md` P6).
- **Terminal attempts** take observations for their receipts only. Precedence when one observation
  could match several rows does not arise: status is one value (§4).
- **Receipts** come from observations alone: `receivedAmount > 0` creates or sets the receipt keyed
  by `url`; `walletAddress` decides the collection it counts for (P9); an `attemptId` of `null` or
  unknown makes it unmatched (P19).
- **No result or event moves a collection or obligation directly.** `close`, `issue`, waivers and
  reminders are the orchestrator's own acts; `paid` follows from receipts (`money-rules.md` §3).

The worked scenario in the examples: attempt `att-0001` is created (02), a guardian is asked for
consent (06–07), approves (08) and submits (09); 10 of 25 USD arrive (10), the same observation is
delivered twice as an event (11, F4), the payer's side reports a failure after the partial (12,
`unknown`: moves nothing), and the request expires with the partial kept (13, F3). Attempt
`att-0002` asks for the remaining 15 (14) and completes (15). Attempt `att-0003`'s creation timed
out (04) and was found by its `attemptId` (05); its consent lapsed (16) — the same path as F1, a
request that expires before approval — and a later payment failed definitely (18), so the
orchestrator may fail it after a read and close it (19).

## 10. Validating

`adapter-contract-examples/` holds 33 messages that must validate and, in `invalid/`, 7 that must
not, each named for the rule it breaks (a `receiving` observation with nothing received, a
`definite_failure` with money sent, a read error with an unknown outcome, a decimal amount, an
`expired` judged on no provider basis, a create result that is not `open`, a refusal with an
unknown outcome).

Validator: **Ajv 8.20.0** (JSON Schema draft 2020-12, `ajv/dist/2020`) with **ajv-formats
2.1.1**, strict mode except `strictTypes`. Both are already installed by Dassie's own workspace
at the pinned revision, so nothing is downloaded. From this repository, with Node 26:

```sh
node notes/adapter-contract-examples/validate.ts \
  ../dassie/node_modules/.pnpm/ajv-formats@2.1.1_ajv@8.20.0/node_modules
```

Result on 8 Dec 2026: 40 of 40 as expected, exit status 0 (*runtime observation* of the validator,
not of a node). An implementation's own output (for example a mock adapter's) is checked the same
way against `adapter-contract.schema.json`.

## 11. What could not be mapped, and open questions

- **G1 (resolved by the owner, 8 Dec: accepted as proposed; now in `money-rules.md` §4 and P22; the
  time source settled in review: the list result's `providerTime`, §5.3). A lost creation that is not found.** `money-rules.md` has `created → failed` only for a
  refused creation, and `created` has no other exit. After an unknown outcome, a list that finds no
  request with the `attemptId` is not a refusal. *Proposed* (needs the owner's or the rules'
  confirmation): treat it as `created → failed` when the list was taken **after the requested
  `expiresAt` has passed by the node's clock, and less than seven days after it**. By then any
  request the lost call created has expired, and unpaid it is kept for seven days after expiry
  (*source:* `UNPAID_RETENTION_MS`); paid it is kept for good. So an own list would show it, and its
  absence means it was never created (*inference*; an own list reaches every request this client
  created, *source:* `crates/dassie-node/src/open_payments/auth.rs`, `listed`). Before that moment the
  attempt stays `created`, and since `created` is active, the obligation can have no other attempt
  meanwhile. With `list: none` no resolution exists and the attempt stays `created`; such a provider
  should not be used for collections (*decision*). Example `05-list-by-attempt.result.absent.json`
  shows the answer; the transition is **not** in `money-rules.md` as written.
- **G2 (resolved by the owner, 8 Dec: `closed_early` stays `complete`). Completed with less than requested.** By `money-rules.md` §4 an attempt is `complete` when
  the request "reports completed", which includes a request closed early with nothing or a part
  received (by the wallet's owner, or by a Dassie node making room). The contract maps it to
  `complete` as written and marks it `completion: "closed_early"`. Nothing is credited wrongly (the
  receipt is what arrived, and the obligation stays open for the rest), but an attempt shown as
  `complete` with nothing received may mislead; whether `closed_early` should map to `expired`
  instead is a question for the rules.
- **G3. Expiry on Dassie rests on an inference.** That an authorised read of an expired, uncompleted
  payment returns no methods follows from two pieces of source (§4) and is *untested*. If a run
  shows otherwise, an adapter for Dassie falls back to `provider_clock`, which itself depends on a
  `Date` header that is *untested*, or to `none`, in which case attempts reach `expired` only as
  `not_found`, a week late.
- **G4. Unmatched receipts need `list-all`.** With the grants a client gets without the owner,
  P19 holds only for requests the orchestrator created (`money-rules.md` §7 already notes it).
- **G5. Payer-side answers on Dassie are untested:** how a continuation reports a denial or a
  lapse, and how a finished outgoing payment presents itself. Both feed only `open → failed`, and
  only with a confirming observation, so a wrong guess cannot credit anything.

Every other transition in `money-rules.md` §4 is triggered by a contract result or event, as §9
shows.
