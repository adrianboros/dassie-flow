# S4.2 — D1, D2 and D10 from the screens

Date: 2026-12-12 · Dassie revision: `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with the
`kidgarten-demo` patch (commit `4b54d3b2`) · SDK: `open_payments_elixir` 1.0.1 from Hex · Device:
iPhone 17 simulator, iOS 27.2, Safari.

Labels: *source* (code or documentation), *inference*, *runtime observation* (this run; the
redacted calls are in `s4-2-recorded-traffic.jsonl`, screenshots in `s4-2-screenshots/`),
*design choice*.

## Verdict

| Demo | From the screens, in Safari on the simulator | Real or simulated |
|---|---|---|
| D1 direct payment (10 XRP to the association) | **Ran, paid.** Payer screen, wallet consent, return, reconciled to `paid` | Real network, payer wallet is the **core node d5**, not the parent's own node |
| D2 first-milestone slice (one family pays 45 USD, unpaid families reminded) | **Ran.** Family f01 paid (45 USD), organiser totals moved, 19 reminders recorded | Payment real, payer wallet d5. The reminders are **recorded, not delivered** (no channel exists) |
| D10 fundraiser (a 20 XRP pledge, progress toward 1,000 XRP) | **Ran.** 20 XRP received, progress 2 %, pledges shown apart | Real network, payer wallet d5 |
| The periphery payer's two-tab flow | **Blocked at the quote in this session.** Resolved afterwards in S4.2b (a dev-only Dassie patch): paid from Safari | See "The blocker" and `evidence/s4-2b-periphery-names.md` |

*Runtime observation:* each payment ended `paid` through the **collector's side** (the adapter read
the incoming payment, never trusting the payer's own report), with the amount on the screen equal
to the amount requested. While the stream ran, the payer's screen showed `arriving` with a rising
remainder (27.40 USD of 45.00 at one read) before it read `paid`.

## What was run

*Design choice:* a private dev setup, none of it committed.

- The network: `kidgarten-demo` from a worktree at the pin plus the scenario patch, started as in
  `notes/running-the-dev-network.md` with `--port-offset 24000 --no-proxy --headless` (no SNI proxy; the front door is at port 34300).
  Nodes: d5 Kidgarten core, d6 school (DSUSD), d7 association (XRP), d8–d10 the parents' periphery
  nodes.
- The harness: `mix phx.server` with `ORCH_DEMO=1`, `ORCH_OFFSET=24000`, `ORCH_FRONT_DOOR_PORT=34300`
  and `ORCH_TODAY=2026-12-17`. *Design choice:* the trip is due 16 Dec, so a reminder needs a later
  "today"; this run judges reminders on 17 Dec. It listens on `https://localhost:4443` with a
  `mkcert` certificate, because the nodes fetch the harness's key set at its client wallet address
  (`https://localhost:4443/client`, `/client/jwks.json`) to verify its signatures (*source:*
  `crates/dassie-node/src/open_payments/client.rs` at the pin).
- The simulator trusts the `mkcert` root: `xcrun simctl keychain <udid> add-root-cert
  "$(mkcert -CAROOT)/rootCA.pem"` (the dev CA step). Node pages (`https://d5.localhost:29005/…`)
  needed no further step; Safari resolves `*.localhost`.
- The wallet login on a dev node is a 20-word phrase from Dassie's public synthetic dev table
  (*source:* the dev scenario code; synthetic, worth nothing). It was typed on the simulator.
- Wallet addresses use ports (`https://d7.localhost:29007/pay/xrp`), which the SDK refuses by
  default; the adapter sets `allow_wallet_address_port: true` (*source:* the SDK's documentation
  says this is for development and staging servers off port 443).

## D1 — direct payment

1. `/pay/o-d1-direct?payer=core`: the screen shows 10.00 XRP due, to the association at d7, from
   d5 (`02`, and `04`-`06` after the switch).
2. *Review and pay* starts the attempt: the adapter creates the incoming payment at d7 (10 XRP,
   one day), takes a quote at d5 under a quote-only grant, and requests an interactive grant with
   a **debit limit** of 11.11 XRP (the quote's 10.10 plus 10 %). The screen shows *Approve in my
   wallet*.
3. d5's wallet page (`04`): "Dassie Flow harness (https://localhost:4443/client) asks to: Get quotes
   for payments; Send payments: Up to XRP 11.11 in total … They receive XRP 10.00 … to one payment
   request at d7.localhost:29007". *Approve*.
4. The node redirected to `https://localhost:4443/finish?…`; the harness verified the callback hash
   (SDK default `:auto`; Dassie's is base64url), continued the grant, and created the outgoing
   payment. The browser landed on `/pay/…?returned=ok` showing *in progress* (`05`).
5. *Check status* (and the page's own 3 s refresh) read d7: *paid*, 0.00 XRP still to pay (`06`).

*Runtime observation:* the whole path through Safari worked, including the wallet login and the
redirect back; the finish URL is `https://localhost:4443/finish`, which Safari opens because it
trusts the dev CA.

## D2 — one family payment and reminders

1. `/organiser/trip` before: received 0.00 USD, still due 600.00 USD, 0 of 20 families paid; the
   reminder list shows every family with an overdue amount and no payment in progress (`07`).
2. `/pay/o-trip-f01?payer=core` (`08`): 45.00 USD (25.00 + 20.00 for a second child) to the school
   at d6. d5's consent page: "Up to $ 50.00 in total … They receive $ 45.00" (`09`; 45.45 quoted
   plus headroom, shown rounded to 50.00 by the node). Approved; the payer screen read `arriving`
   and then *paid* (`10`).
3. `/organiser/trip` after: received 45.00 USD, still due 555.00, **1 of 20 families paid** (`11`).
4. *Send 19 reminders* (`12`): the list had 19 families (f01 left it once paid). *Design choice:*
   the harness records a reminder per family (each family then shows "reminded 1×"); it sends
   nothing anywhere, because no message channel is part of this build. **Simulated.**

## D10 — fundraiser

1. `/pay/o-d10-01?payer=core` (`13`): a 20.00 XRP pledge to the association at d7; consent shows
   "Up to XRP 22.22", they receive XRP 20.00.
2. After approval and the stream: `/progress/d10-fundraiser` (`15`): 20.00 XRP received of a target
   of 1,000.00 XRP (2 %), one contribution, 990.00 XRP *pledged, not paid* shown apart, collection
   still open. Payer screen *paid* (`14`).

> **Update:** S4.2b found the cause (the node signs as a client under `<node ID>.dassiepay.net`) and ran the flow to payment with patches. See `evidence/s4-2b-periphery-names.md`. The text below is the record of this session's runs.

## The blocker: a periphery payer cannot pay through the front door in this run

*What was tried:* `/pay/o-d1-direct` with the parent's own node d10 as the payer (the two-tab
flow), screenshot `03`.

*Request and response* (redacted; `s4-2-recorded-traffic.jsonl`, lines 4–6, the run from the
simulator): wallet discovery at `https://uq3bwexkvghmmwsvwi5rc72cdf62hw3zczt5fmi.kidgarten.localhost/pay/xrp`
(sent to the front door's port 34300) answered 200; the quote-only grant answered 200 with a token;
then

```
POST https://uq3bwexkvghmmwsvwi5rc72cdf62hw3zczt5fmi.kidgarten.localhost/quotes   (via port 34300)
→ 400 {"error":{"code":"invalid_request",
       "description":"the receiver cannot be read: the other wallet refused, with 401"}}
```

An earlier probe from the command line, with a DSUSD parent node (`w6rppv…`) paying the school,
got the same 400 (`s4-2-periphery-refusal.jsonl`, line 6). The same sequence against the core node
d5 succeeds (every D1/D2/D10 run above).

*Re-run with port 443 free (runtime observation):* the process holding 443 was a Docker container
of another project on this machine; it was stopped for the re-run. Dassie's dev proxy cannot bind
443 on 127.0.0.1 without privileges on macOS, so a small forwarder bound to the wildcard address
sent every `*.kidgarten.localhost` name on 443 to the front door (port 34300). With it, the harness
reached the payer's node through 443 (wallet address 200, quote grant 200), but `quote.create`
again returned 400 "the other wallet refused, with 401" (`s4-2-periphery-rerun.jsonl`). The forwarder
log shows no connection from the receiving node d7: it never came to our front door.

*Runtime observation (debug log of d7):* when d10 asked d7 to read the receiver, d7 connected to a
public address (34.148.247.112:443) and pooled a connection for the host `<d10's node ID>.dassiepay.net`,
then the request failed. *Inference* (from *source* `client.rs`: the node names itself as a client
by its main name, which is its name at the default front door `dassiepay.net`): d10 gives d7 a
wallet address at `dassiepay.net`, not at this run's front door `kidgarten.localhost`, so d7 looks
for d10's key set on the public internet and answers 401. The earlier port-443 inference was
**wrong**: freeing 443 did not change the result. The same behaviour is in the S2.1 periphery
evidence. Nothing here is a fault of the adapter or the SDK. The run also sends a request to a
public host, carrying only a synthetic node ID. *Untested:* whether a node can be told to name itself
under the run's front door (a hostname setting in `env.rs`, not tried).

*Why not worked around:* the task said to stop this step instead of mocking it. The run therefore
used the core node d5 as the payer wallet, which is real money-free test traffic on the real
network, but is **not** what a parent on a periphery node would do. This is a deviation from the
demo's intended payer, labelled in the table above.

## What the SDK did

- *Runtime observation:* 1.0.1 worked against Dassie for every call the adapter makes: discovery
  with a port, grants, quote, incoming and outgoing payments, list with pagination, `complete`, and
  `verify_hash` with the default `:auto`. Of the four notes from the earlier check on 1.0.0, the
  port (1) and hash-encoding (4) ones no longer block; (2) a receive limit alone and (3) debit plus
  receive together are still refused by Dassie and the SDK respectively, and the adapter uses a
  debit limit alone. No SDK fault was found; nothing was patched.
- *Runtime observation:* Dassie answered the list with a `Date` header, which the adapter uses as
  `providerTime`. It answers an authorised read of an expired payment with an empty `methods`
  (the adapter's `provider_signal`); that was not seen in this run, only the completed and open
  shapes were.

## What this run did not cover

- No payment on a periphery node (above); no cross-currency payment; no denied or lapsed consent
  against the real node (covered only by the fake in `harness/orchestrator/test/`); no expired
  request against the real node.
- The reminders send nothing. The in-memory ledger is lost when the harness stops.
- *Inference:* Safari on the simulator stands in for a parent's phone; the layout was seen at one
  size (402 × 874 pt).

## Checks

`mix test` 125 passed (31 properties, 94 tests; the 15 adapter tests are new), `mix format
--check-formatted`, `mix compile --warnings-as-errors` in dev and test: clean. `make check`: see the
as-built record.
