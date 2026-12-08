# Payments: the Open Payments a node serves, and the life of an incoming payment

Which Open Payments operations a Dassie node serves, with which limits; how an incoming payment
lives, closes and is deleted; how an outgoing payment is funded and ends; and which operations an
Open Payments client (such as a test harness) needs that a node does not serve.

**Revision.** Every *source* tag is at Dassie commit `610efe75` (the pin in `README.md`); paths are
relative to the Dassie repository. Labels: **source**, **inference**, **untested**. Nothing was run
for this note.

Read with: [stream.md](stream.md) (how money moves under a payment), [ledger.md](ledger.md)
(where it is booked), [hubs.md](hubs.md) (where it is kept), [front-doors.md](front-doors.md)
(nodes without a hostname).

## What a node serves

- **Open Payments v1.4.0 in full as its specs define it:** wallet addresses, a GNAP authorization
  server and a resource server, for other wallets and third-party clients; the node is also an
  Open Payments client of other wallets. Its owner's Receive and Send go through the same code over
  RPC. *source: `spec/areas/payments.md` (intro), `spec/decisions/open-payments.md`*
- **Not served:** SPSP, card authorization, STREAM receipts (RFC 39). Payment pointers are accepted
  as input syntax only. *source: `spec/areas/payments.md` (intro), `spec/areas/stream.md#receipts`*
- **Pinned against the reference client:** `@interledger/open-payments` runs against the node in
  the interop tests; grant windows are computed as Rafiki computes them. *source:
  `spec/areas/payments.md` (intro)*
- **Served only once the node is set up,** and only under its own names; a name not on its list is
  refused with 421. *source: `spec/areas/payments.md#wallet-addresses`, `#the-nodes-names`*
- **Every answer is signed** with the node key (RFC 9421, tag `dassie`), errors too, so a
  Dassie-aware client can tell the node answered and not a front door. *source:
  `spec/areas/payments.md#signed-responses`*

### Routes

*source: `crates/dassie-node/src/http/open_payments/mod.rs` (`route`), `incoming.rs`,
`spending.rs`, `grants.rs`*

| Method and path | What |
|---|---|
| `GET`/`HEAD` `/pay/<asset>`, `/.well-known/pay` | wallet address document (one per asset: `usd`, `xrp`, `dsusd`, …) |
| `GET`/`HEAD` `<wallet path>/jwks.json` | the node's client key set |
| `POST /gnap` | grant request |
| `GET /gnap/interact/{id}/{key}` | interaction redirect (node with a hostname); `…/state` the grant's signed state |
| `POST`/`DELETE /gnap/continue/{id}` | continue / revoke a grant |
| `POST`/`DELETE /gnap/token/{id}` | rotate / revoke an access token |
| `POST /incoming-payments`, `GET /incoming-payments` | create, list |
| `GET`/`HEAD /incoming-payments/{id}`, `POST …/{id}/complete` | read, complete |
| `POST /quotes`, `GET /quotes/{id}` | create, read |
| `POST /outgoing-payments`, `GET /outgoing-payments`, `GET /outgoing-payments/{id}` | create, list, read |
| `GET /outgoing-payment-grant` | what a grant has spent |

- **A node without a hostname serves no interaction redirect under its names:** a front door
  answers that route itself and follows the grant's signed state; the node refuses it. *source:
  `spec/areas/payments.md#the-owners-consent`*

### Wallet addresses

- **One wallet address per asset:** `https://<name>/pay/<asset>`, the asset named for people
  (`usd`, `xrp`, `dsusd`, `rlusd`), never by a ledger or hub. `$name` names the default asset.
  *source: `spec/areas/payments.md#wallet-addresses`, `spec/decisions/one-address-per-asset.md`*
- **It books on the ledger the asset arrives on:** the node's settlement hub's ledger where it is in
  one (everything over Interledger arrives there), otherwise the asset's own ledger. *source:
  same*
- The document may carry a `dassie` object with the node's ID, which other clients ignore. *source:
  `spec/areas/payments.md#the-dassie-field`*

### Grants

- **Need the owner (interactive, no directed identity):** any outgoing-payment access, any
  `list-all`, `read-all` on quotes, and a subject request. *source:
  `spec/areas/payments.md#the-owners-consent`*
- **Approved at once:** incoming-payment and quote grants without those actions. **Reading any
  incoming payment needs no owner:** a sender's wallet reads it to learn how to pay it. *source:
  same*
- **Where the owner decides:** in the node's wallet (consent page) or its paired app, which learns
  of waiting grants over RPC (`SubscribePendingGrants`). There is no Open Payments call that
  approves a grant. *source: same; inference for "no call"*
- **Limits:** a grant is bound to its client's key; a debit limit is required where any limit is
  set (a receive limit alone is refused); a debit limit must be in the wallet address's asset;
  only one item per wallet address may allow `create`; limits are reserved at creation in the
  interval's window (windows of at least a minute). *source:
  `spec/areas/payments.md#what-a-grant-allows`*

| Limit | Value | Source |
|---|---|---|
| Access token lifetime | 1 hour | `crates/dassie-node/src/open_payments/auth.rs` `ACCESS_TOKEN_LIFETIME_MS` |
| A grant waiting for the owner lapses after | 10 minutes | same, `PENDING_GRANT_LIFETIME_MS` |
| Grants kept | 16,384; the owner's side keeps 1/16 strangers cannot take; one client at most 1/64, one network (IPv4 /24, IPv6 /56) at most 1/16 | `store/gnap.rs` `MAX_GRANTS`; `auth.rs` |
| Grants waiting for the owner | 256; one client at most 4 | `open_payments/consent.rs` `MAX_PENDING_GRANTS`; `auth.rs` `MAX_PENDING_PER_CLIENT` |
| A token can be rotated for | 90 days | `store/gnap.rs` `ROTATABLE_MS` |
| Request body | 16 KiB | `http/open_payments/mod.rs` `MAX_BODY_BYTES` |
| Requests | rate-limited per client address, tighter for whatever creates state | `spec/areas/payments.md#http-routes` (values not in the spec) |

## The life of an incoming payment

- **Created** by the owner (Receive, over RPC) or a client (`POST /incoming-payments` under an
  incoming-payment grant). It lives on the ledger of one wallet address and no other. *source:
  `spec/areas/payments.md#wallet-addresses`, `#the-owners-side`*
- **Expiry,** `crates/dassie-node/src/engine/core/incoming.rs` `IncomingPolicy::DEFAULT`
  (lines 97–103), checked in `create_incoming_payment` (lines 449–460): *source*

| | Owner's | Client's |
|---|---|---|
| Default when none is named | 24 hours | 24 hours |
| Longest allowed | 30 days | **7 days** |
| Most open at once (all ledgers) | 1,024 | 4,096 |

  An expiry in the past or beyond the longest is refused ("at most 7 days away" for a client).
- **Paid over STREAM:** each read hands out fresh credentials, one STREAM connection per paying
  payment; packets are fulfilled only while the payment is open and only up to what it still
  expects, plus a tolerance (less than half a ten-thousandth of the unit, never more than a
  thousandth of the amount). At most 32 connections; an idle one that paid less than dust gives its
  place to a new payer. *source: `spec/areas/payments.md#receiving`, `incoming.rs`
  `MAX_CONNECTIONS_PER_PAYMENT`*
- **Completes** when what it received reaches its amount (never short), or when the owner or a
  client completes it (`POST …/complete`). `receivedAmount` may exceed `incomingAmount` by the
  tolerance. *source: `spec/areas/payments.md#receiving`*
- **Closed to make room:** when clients' share is full (4,096), the oldest *client-created*
  payment that received nothing is closed (completed as of now) for a new one; the owner's are
  never closed so. If none is unpaid, the request is refused (429). Expired ones are forgotten from
  memory first. *source: `incoming.rs` `make_room`, `close_incoming`; `http/open_payments/incoming.rs`
  maps `Exhausted` to 429*
- **Expires:** past `expires_at_ms` it takes no packet, and reading or completing it says it has
  expired. *source: `incoming.rs` (lines 273, 604)*
- **Deleted:** an incoming payment that **received nothing** is deleted **7 days** after it
  completed, closed or expired (`UNPAID_RETENTION_MS`); one that received anything is kept. What
  each connection of a completed payment received is kept 10 minutes (`FINISHED_RETENTION_MS`, at
  least the 10-minute outgoing deadline), so a sender that lost a Fulfill learns its money arrived.
  Pruning runs when payments are created or listed. *source:
  `crates/dassie-node/src/store/payments.rs` (lines 17, 23, 370–391); callers in
  `http/open_payments/incoming.rs` line 109, `rpc/payments.rs` line 224*
- **Inference:** a payment request handed to a payer can disappear before use (closed for room,
  expired, or deleted after a week unpaid). An application should keep its own record of what is
  owed and create incoming payments on demand, not treat one as long-lived.

## Outgoing payments and quotes

- **Quotes** measure the route with a STREAM rate probe, even within one asset, and pay from the
  ledger the route starts on; the node's own endpoints never convert. A quote is payable for
  **5 minutes**. Rate probes: 8 slots, 2 the owner's alone, a client at most 2, each probe at most
  10 s. *source: `spec/areas/payments.md#outgoing-payments`;
  `open_payments/spending.rs` `QUOTE_LIFETIME_MS`; `engine/core/probes.rs`*
- **Credentials are used once:** no two outgoing payments to the same destination; read an
  incoming payment again for each payment. *source: `spec/areas/payments.md#outgoing-payments`*
- **Funding over a hub:** the owner's funds on the hub's ledger, plus what the owner book can move
  in while the hub takes deposits and made progress lately. A payment not yet covered waits,
  looking again every second, until covered or its deadline; it never fails for want of funds
  meanwhile. *source: same; `engine/core/payers.rs` `FUNDS_WAIT_MS`*
- **Deadline 10 minutes;** at most 16 sending, 4,096 unfinished. A path that keeps failing is
  retried with a wait doubling to 1 minute, within the deadline. *source: `payers.rs`
  `OUTGOING_DEADLINE_MS`, `MAX_SENDING`, `MAX_UNFINISHED`, `STOPPED_WAIT_MAX_MS`*
- **Never debits more than its debit amount,** across crashes; it ends only with no packet in
  flight, so what it says it sent is final. A receiver's `NoError` close means "takes no more",
  `ApplicationError` "stopped short". *source: `spec/areas/payments.md#outgoing-payments`*
- **To a wallet address,** the owner's Send first creates an incoming payment there, which outlasts
  the quote. *source: `spec/areas/payments.md#the-owners-send`*

## Operations a harness needs, against what the node serves

The harness flow is the usual Open Payments payment: discover the payee, get a receiving grant,
create an incoming payment, get a quote, get the payer's interactive approval, create the outgoing
payment, read status on both sides.

| Operation the harness needs | Served? | Notes | Label |
|---|---|---|---|
| Read wallet address (payer and payee) | yes | one per asset; `$name` for the default | source |
| Read the client's key set (`jwks.json`) | yes | the node's own key, for its requests to others | source |
| Non-interactive grant for `incoming-payment` create/read | yes | approved at once | source |
| Create incoming payment with amount and expiry | yes | client expiry ≤ 7 days, default 24 h | source |
| Read incoming payment (payee and payer side) | yes | no owner needed; fresh credentials on each read | source |
| List incoming payments | yes | `list-all` needs the owner | source |
| Complete incoming payment | yes | | source |
| Quote grant and create quote | yes | quote valid 5 min | source |
| Interactive grant for `outgoing-payment` (redirect, finish URI, interaction hash) | yes | the node with a hostname redirects to its consent page; without one a front door serves the redirect | source |
| **Approve the grant as the payer** | **no Open Payments call** | the owner approves in the node's wallet or paired app; a harness drives the wallet page or the owner's RPC (`SubscribePendingGrants`), not Open Payments | inference |
| Continue grant, rotate and revoke token | yes | token 1 h; rotatable 90 days | source |
| Create outgoing payment from a quote | yes | debit limit in the wallet address's asset | source |
| Read outgoing payment status | yes | | source |
| What a grant spent (`/outgoing-payment-grant`) | yes | | source |
| SPSP (`application/spsp4+json`) | **no** | not served by decision | source |
| STREAM receipts | **no** | not issued | source |
| Pay raw STREAM credentials (ILP address + secret) | not over Open Payments | the owner's RPC only | source |

**Inference:** none of the operations an Open Payments payment needs is missing; the gap is the
payer's approval, which is in the node's own wallet by design and needs the harness to act as the
owner. Behaviour of each against the Elixir and Node SDKs is *untested*.
