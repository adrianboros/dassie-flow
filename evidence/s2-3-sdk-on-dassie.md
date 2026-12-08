# S2.3 run log: the Open Payments Elixir SDK against a Dassie node

The Elixir Open Payments SDK, `open_payments_elixir` **1.0.0 from Hex**, driven against nodes of the
`kidgarten-demo` dev scenario: wallet address, receiving grant and incoming payment, interactive
outgoing-payment grant approved by the node's owner in the node's wallet, quote, outgoing payment,
and the status reads on both sides. Two payments completed: the Kidgarten node d5 → the school d6
(1 DSUSD, same asset) and the association d7 → the school d6 (XRP → 1 DSUSD, converted by d5).

Labels: **source** (Dassie `610efe75`, paths relative to Dassie's repository; SDK at tag `v1.0.0`,
commit `bf97d71b`, paths relative to its repository), **inference**, **runtime observation** (logs in
[`s2-3-logs/`](s2-3-logs/); home paths shortened to `~`).

**Result in one line (runtime observation):** every operation a payment needs passed against
Dassie, with four interoperability findings: the SDK refuses a wallet address URL with a port (so
dev nodes off port 443 cannot be discovered as they name themselves); the SDK's README example's
receive limit alone is refused by Dassie; the SDK refuses a debit and a receive limit together,
which Dassie would take; and the SDK's default interaction-hash encoding is not the one Dassie
writes. None stopped a payment once the client chose the working form; each is a note for the
SDK (none filed), not a blocker for the demo network.

## What was run

- **Network (runtime observation):** `kidgarten-demo` from [`../patches/demo-scenario.patch`](../patches/demo-scenario.patch)
  (commit `4b54d3b2` on a separate worktree, the pinned node binary passed with `--dassie`),
  started from a new state directory:

      node --run dev -- --scenario kidgarten-demo --state-dir ~/dassie-dev/s2-3-demo \
        --port-offset 23000 --no-proxy --headless --dassie <dassie>/target/debug/dassie

  Log: [`s2-3-logs/dev-run.txt`](s2-3-logs/dev-run.txt). Node N's HTTPS port is 28000 + N.
  Before paying, d5 showed `peers: 5` and both hubs `4 of 4 validators answering`.
- **Clients (runtime observation):**

| Client | Revision | Used for |
|---|---|---|
| [`../harness/s2-3-sdk-check/`](../harness/s2-3-sdk-check/), a throwaway Mix project calling the SDK directly | SDK Hex 1.0.0 (`mix.lock`) | every operation of the flow, in order |
| The `open-payments` CLI of the public repository `adrianboros/open-payments-elixir-snippets` | commit `3dfed934`, escript built with `MIX_ENV=prod`; it reports `SDK 1.0.0`, Open Payments specification 1.5.0 | discovery with a port; public and signed reads of the incoming payment, quote and outgoing payment (with tokens the harness obtained) |

  The CLI drives one operation per command and cannot reach a dev node's wallet address (finding
  1), so the full sequence was run from the Mix project; the CLI was run against the same
  resources at the end of each run.
- **How the harness reaches the nodes (source: the SDK's `OpenPayments.Transport`, `Client.new_public/1`
  options):** the SDK accepts a Req adapter module as a transport option. The harness's adapter
  (`S23.DevRoute`) sends a request for `https://dN.localhost/…` (port 443) to node N's own port and
  writes every request and response to a JSON-lines record, with tokens, signatures, nonces,
  interaction keys and STREAM secrets redacted. Requests that carry a port go out unchanged.
  TLS: the dev environment's mkcert CA is in this machine's trust store, and OTP trusted it with no
  option (**runtime observation**: the CLI's public read of a dev node answered 404, not a TLS error).
- **How the node identifies the client:** the harness serves the client's wallet address and key set
  at `https://localhost:33401/client` and `/client/jwks.json` under a certificate from the same dev
  CA, and names that URL in each grant's `client` field, as Dassie's own third-party test serves the
  reference client (**source:** `tests/e2e/third_party_test.ts`, `serveClient`).
- **Owner's approval (runtime observation):** in the built-in browser of the desktop app, signed in to
  the payer's wallet through the dev dashboard's "Open dN's wallet" link, the interaction URL opened
  the wallet's consent page ("An app asks for access", the client's name and URL, "Up to $ 2.00 in
  total from your USD wallet", "They receive $ 1.00 … One payment request at d6.localhost:28006");
  **Approve** sent the browser to the client's finish URI with `hash` and `interact_ref`.

Three runs, each a new client process on the same network:

| Run | Payer → payee | Ended | Output / record |
|---|---|---|---|
| 1 | d5 `/pay/dsusd` → d6 `/pay/dsusd` | stopped at the outgoing grant (receive limit alone, finding 2) | [`sdk-run1-d5-d6.out`](s2-3-logs/sdk-run1-d5-d6.out), [`.jsonl`](s2-3-logs/sdk-run1-d5-d6.jsonl) |
| 2 | d5 `/pay/dsusd` → d6 `/pay/dsusd`, 1 DSUSD | **completed** | [`sdk-run2-d5-d6.out`](s2-3-logs/sdk-run2-d5-d6.out), [`.jsonl`](s2-3-logs/sdk-run2-d5-d6.jsonl), [`status-after-run2.txt`](s2-3-logs/status-after-run2.txt) |
| 3 | d7 `/pay/xrp` → d6 `/pay/dsusd`, 1 DSUSD from XRP | **completed** | [`sdk-run3-d7-d6.out`](s2-3-logs/sdk-run3-d7-d6.out), [`.jsonl`](s2-3-logs/sdk-run3-d7-d6.jsonl), [`status-before-run3.txt`](s2-3-logs/status-before-run3.txt), [`status-after-run3.txt`](s2-3-logs/status-after-run3.txt) |

## Operation by operation (runtime observation; run 2, and run 3 where it differs)

Request and response of each are in the run's `.jsonl` record under the operation's `label`.

| # | Operation (SDK call) | Client | Result | What came back |
|---|---|---|---|---|
| 1 | Wallet address with the node's port, `WalletAddress.get("https://d6.localhost:28006/pay/dsusd")` | SDK, CLI | **fail** (no request sent) | `kind=validation`: "must be a wallet URL without user-info, port, query or fragment; HTTP development URLs may use a port". CLI `wallet get` the same, exit 2. Finding 1 |
| 2 | Wallet address without a port, `WalletAddress.get("https://d6.localhost/pay/dsusd")` (and payer) | SDK via the adapter | **pass** | 200; `id` `https://d6.localhost:28006/pay/dsusd`, `assetCode` USD, scale 9, `authServer` and `resourceServer` with the port, `dassie.nodeId`. The SDK does not compare the returned `id` with the URL asked for (**source:** `lib/open_payments/wallet_address.ex`) |
| 3 | Key set, `WalletAddress.get_keys` | SDK | **pass** | one Ed25519 key, `kid` `dassie-…` |
| 4 | Receiving grant with the SDK's default `client` (its configured port-less wallet URL) | SDK | **fail**, as expected | 401 `invalid_client`: "the client's keys: the other wallet cannot be reached … (Connect)": the node went to port 443 for the client's key set |
| 5 | Receiving grant, `Grant.request`, `incoming-payment` create/read/list/complete, `client` = the harness's URL with port | SDK | **pass** | approved at once; token `expires_in` 3600; `manage` and `continue` URIs |
| 6 | `IncomingPayment.create`, 1.000000000 USD, no expiry | SDK | **pass** | `completed: false`, `expiresAt` 24 h after `createdAt`; one `ilp` method on `…stream-hub-xrpl-testnet-dsusd.…` (the DSUSD hub ledger) |
| 7 | `IncomingPayment.get` (signed) and `get_public` | SDK; CLI at the end | **pass** | full resource; public view `authServer` and `receivedAmount` 0 |
| 8 | Outgoing grant, receive limit alone (the shape of the SDK README's staged example) | SDK | **fail** | 400 `invalid_request` "the grant request is not accepted". Finding 2 |
| 9 | Outgoing grant, debit and receive limits together | SDK | **fail** (no request sent) | `kind=validation`: "debitAmount and receiveAmount are mutually exclusive". Finding 3 |
| 10 | Outgoing grant, quote create/read + `outgoing-payment` create/read, limits `receiver` + `debitAmount` 2 USD (run 3: 4 XRP), interactive redirect | SDK | **pass** | pending: `interact.redirect` `https://d5.localhost:28005/gnap/interact/<id>/<key>`, `continue` with `wait` 5 |
| 11 | Owner's approval in the payer's wallet | browser | **pass** | consent page, Approve, redirect to the finish URI |
| 12 | `Interaction.verify_hash`, SDK default encoding | SDK | **fail** | `kind=validation`: "must be a canonical SHA-256 hash in the selected encoding". Finding 4 |
| 12b | `Interaction.verify_hash`, `encoding: :base64url` (run 3) | SDK | **pass** | |
| 13 | `Grant.continue` with `interact_ref` | SDK | **pass** | token for the granted access, limits echoed |
| 14 | `Quote.create` for the incoming payment, method `ilp` | SDK; CLI `quote get` | **pass** | run 2: debit 1.010101011 USD for receive 1.000000000 USD, `expiresAt` 5 min after `createdAt`. Run 3: debit 2.276617443 XRP for 1.000000000 USD |
| 15 | `OutgoingPayment.create` from the quote | SDK | **pass** | `failed: false`; `grantSpentDebitAmount` = the quote's debit; `grantSpentReceiveAmount` 1 USD |
| 16 | `OutgoingPayment.get` after the payee's payment completed | SDK; CLI `outgoing get` | **pass** | run 2 `sentAmount` 1.000000000 USD; run 3 `sentAmount` 2.255687257 XRP |
| 17 | `OutgoingPayment.list` | SDK | **fail**, as granted | 403 "the grant does not allow listing outgoing payments": the grant asked for create and read only |
| 18 | `OutgoingPayment.get_grant_spent_amounts` | SDK | **pass** | run 2 debit 1.000000000 USD, receive 1.000000000 USD. Run 3 debit 2.255687257 XRP, receive **1.000000000 labelled XRP** (see "Odd figures") |
| 19 | `IncomingPayment.get` after | SDK; CLI `incoming get` | **pass** | `completed: true`, `receivedAmount` 1.000000000 USD, `methods: []` |
| 20 | `IncomingPayment.list` | SDK | **pass** | both of the run's incoming payments, pagination cursors |
| 21 | `IncomingPayment.complete` on the completed payment | SDK | **pass** | 200, `completed: true` |

Not tried: token rotation and revocation, grant cancellation, a payer behind the front door (the
parents' periphery nodes), an incoming payment with an expiry over 7 days.

## What moved (runtime observation, `dassie status`)

- **Run 2:** d5's DSUSD hub ledger 97.39996 → 96.39995 USD; d6 received 1.000000000 USD by its
  incoming payment (its hub ledger read 98.79994 after; not read before this run).
- **Run 3:** d7's XRP hub ledger 97.79998 → 95.544252743 (−2.2557); d5's XRP hub ledger 97.59997 →
  99.855587257 (+2.2556) and its DSUSD hub ledger 96.39995 → 95.39993 (−1.00002); d6's DSUSD hub
  ledger 98.79994 → 99.7999 (+0.99996). **d5 converted**, at about 0.4433 USD per XRP (1 USD for
  2.2557 XRP; dev spot 0.5, **source:** `apps/dev/src/rates.ts`), the same curve rate S3.2 saw at
  d5. **Inference:** route d7 → d5 → d6, as every payment of S3.2; packet traces were not read in
  this session.

## Findings for the SDK (notes, not filed; the SDK was not changed)

1. **A wallet address with a port is refused, on HTTPS.** `OpenPayments.WalletAddress.URL` allows a
   port only on `http` with `allow_http` (**source:** `lib/open_payments/wallet_address/url.ex`);
   payment pointers with a port are refused too (`payment_pointer.ex`, `@forbidden_components`).
   Dassie's dev nodes name themselves with their port whenever the dev proxy on 443 is not used
   (`https://d6.localhost:28006/pay/dsusd`), and Dassie accepts ports in wallet addresses
   (**source:** `crates/dassie-payments/src/pointer.rs`, `check_wallet_address` requires only
   `https`, no query or fragment; its tests expand `$d2.localhost:5002/pay/usd`). Resource and auth
   URLs with a port are accepted by the SDK (`request/url.ex`), so only discovery and the client's
   own identity are affected. **Consequences seen:** discovery needs the node on 443 (or an adapter,
   as here); the SDK's configured client identity cannot be a dev client server with a port, so the
   client's wallet address had to be given in each grant's `client` field (the SDK accepts that,
   **source:** `grant.ex` `prepare_payload`, `Map.put_new`). The README says the rule follows the
   Open Payments wallet-address URL rules; whether those forbid a port on HTTPS was not checked here.
2. **The README's staged example does not work against Dassie as written:** it limits the outgoing
   grant by `receiveAmount` alone, which Dassie refuses by design (**source:**
   `crates/dassie-payments/src/gnap.rs:188`; `spec/decisions/receive-limit-alone.md`;
   `spec/areas/payments.md`). Dassie's own test notes the same gap in the Node client
   (`tests/e2e/third_party_test.ts`, `requestGrant`).
3. **Debit and receive limits together are refused by the SDK** before sending ("mutually
   exclusive"), while Dassie takes both (**source:** `crates/dassie-payments/src/gnap.rs:814`, "a
   debit limit leaves what is received free"; its third-party test grants both). With 2 and 3 together the
   only grant both accept is a **debit limit alone**.
4. **Interaction hash encoding:** Dassie writes the hash as unpadded base64url, GNAP RFC 9635
   §4.2.3 (**source:** `crates/dassie-payments/src/gnap.rs:655-661`, `URL_SAFE_NO_PAD`), and accepts
   padded standard Base64 when it checks one. The SDK's `verify_hash` defaults to padded Base64 with
   no detection or fallback (**source:** `lib/open_payments/interaction.ex` moduledoc), so a client
   that keeps the default refuses Dassie's callback; `encoding: :base64url` passes (run 3).

## Odd figures (runtime observation; not SDK)

- **`spentReceiveAmount` labelled in the payer's asset.** Run 3's grant-spent read gave receive
  `1000000000` **XRP** for a payment that delivered 1 USD; `POST /outgoing-payments` labelled the same
  figure USD. **Source:** `crates/dassie-node/src/http/open_payments/spending.rs:387-397` takes the
  receive asset from the grant's receive limit and falls back to the debit wallet's asset when there
  is none; lines 252-260 take it from the payment's receive amount. A Dassie inconsistency for
  cross-asset grants without a receive limit (the only kind finding 3 leaves).
- **Grant spend vs quote:** the grant's spent debit (1.000000000 USD; 2.255687257 XRP) is what was
  sent, not the quote's debit (1.010101011; 2.276617443). **Source:** the quote debits the probed
  rate less STREAM's 1 % slippage, and what the payment does not send goes back to the grant
  (`tests/e2e/third_party_test.ts`, comment on `QUOTED`). This also explains the gap between quote
  and paid amount that S2.1 and S2.2 left as inference.
- **d5 owed d6 0.2375 USD before any payment of this session** (`status` before run 2); not explained.

## Stopped (runtime observation)

`kill -TERM` on the dev server's `dev.pid`: `stopping…`; then no `dassie`, fake ledger, front door,
dev server or harness process, and nothing listening on ports 23000–33999. The worktree was removed.
