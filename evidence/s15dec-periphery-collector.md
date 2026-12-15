# 15 Dec probe: can a periphery node receive money?

One 1 USD payment from d8 into d9's dollar address on a clean `kidgarten-demo` network, then the
other direction and a cross-asset payment into d10. Run on 15 December 2026. Labels: *source*,
*inference*, *runtime observation* (run logs in
[`s15dec-periphery-collector-logs/`](s15dec-periphery-collector-logs/); test assets only; the
STREAM credentials of the incoming payments are redacted in the logs).

**Result (runtime observation): PASS.** A periphery node receives. d9 resolved through the front
door, accepted an incoming-payment grant and an incoming payment from an ordinary Open Payments
client, received 1.00 USD from d8, and reported the payment completed; the same worked into d8, and
into d10's XRP address from d9 (cross-asset). Nothing failed, so the fallback (the association d7 as
an Open Payments payer) was **not** run.

## What ran

| Part | What |
|---|---|
| Dassie | a new worktree at `610efe75` with `demo-scenario.patch`, `periphery-main-name.patch`, `front-door-consent-csp.patch` applied by `git am` (HEAD `ed5722dc`), built as `../notes/running-the-dev-network.md` says; removed afterwards |
| Network | `kidgarten-demo`, offset 27000, one new state directory (log: "starting kidgarten-demo from scratch"), `--no-proxy --headless --no-watch`; ready (d5 `peers: 5`, both hubs 4 of 4) at the sixth 3-second poll after "is running" |
| Port 443 | free before the run; the loopback forwarder `../harness/dev-443-forwarder/forward-443.ts` to the front door (37300), only for the payer side (see step 3c) |
| Receiving side | [`../harness/s15dec-periphery-probe/receive.exs`](../harness/s15dec-periphery-probe/receive.exs): the Open Payments Elixir SDK 1.0.1 as an authenticated client (client wallet address on `https://localhost:37401`, a fresh Ed25519 key), through the front door's port (the same routing adapter as `../harness/s5-3-front-door/grant.exs`) |
| Paying side | steps 2 and 3a, 3b: [`pay_to.ts`](../harness/s15dec-periphery-probe/pay_to.ts), `stream_pay.ts` changed to pay credentials it is given, from the payer node's own BTP endpoint over STREAM. Step 3c: the payer node's owner `quoteSend` and `sendPayment` (`../harness/s5-1-books/opay.ts`), which is the node's own Open Payments client |
| Not used | the orchestrator's consent flow (an approval in the payer's wallet in a browser); no phone, no browser |

## The table

| # | Step | Result (runtime observation) | What it decides |
|---|---|---|---|
| 1a | Resolve `https://zlaagg2u2…kidgarten.localhost/pay/dsusd` (d9) with the SDK | **200**; wallet id = the same URL; auth server `…/gnap` and resource server on the same name; asset USD, scale 9 | S1, S2, S3, S6: a teacher's or parent's dollar address resolves like the school's |
| 1b | Incoming-payment grant (`create`, `read`) at d9's auth server | granted, token present, 35 ms after 1a | d9 accepts an outside client with no consent step, as d7 and d6 did (`s5-3-d7.md`) |
| 1c | Create an incoming payment at d9, 1.00 USD | **201**, `incomingAmount` 1000000000, `receivedAmount` 0, not completed, one STREAM method (ILP address on `hub-xrpl-testnet-dsusd`, route `test.das.<d5>.<d9>…`, via d5) | the receiving side of D2/D4, at a periphery node |
| 2a | Pay it 1 USD from d8 (`pay_to.ts`, d8's BTP, ledger `hub-xrpl-testnet-dsusd+usd`) | `sent 1000000000 of 1000000000`; 0.69 s | a periphery payer reaches a periphery receiver through d5 |
| 2b | Read the payment back with the SDK and with d9's owner RPC | `receivedAmount` **1000000000** USD, **completed: true**; d9's `listIncomingPayments`: `paidInFull` true, `client` = the probe's client, completed 08:49:18.114Z | the collector's node reports what it received, which is what credits an obligation |
| 3a | d9 → d8, 1.00 USD (a new incoming payment at d8's `/pay/dsusd`) | passed: received 1000000000, completed true | the other direction; d8 as a collector (S1) |
| 3b | d9 (DSUSD) → d10's `/pay/xrp`, **1 USD sent**, incoming amount 10 XRP | received **1.999950973 XRP**, not completed (by design: 1.99995 of 10) | cross-asset into a periphery node (S4's mirror); see the cost below |
| 3c | d8 → d9 over Open Payments by d8's own node (quote, outgoing payment) | quote: pay up to 1.010101011 USD to deliver 1.000000000; outgoing payment **completed**, `sentAmount` and `deliveredAmount` 1000000000, 1.06 s from request to end | a periphery node as a **payer and** receiver, both signing as their front door names; the whole path of a collection without a core node at either end |
| 4 | Fallback: d7 as a payer into d6 | **not run**: the probe passed | S5 still rests on d7 as a payer, *untested* |

## What the receiving node needed (runtime observation, with the source for each)

- **A name that reaches it.** `<node ID>.kidgarten.localhost`, which the scenario gives each parent node
  (`DASSIE_PUBLIC_NAMES`, `../notes/demo-network.md`). d9's `status` lists it and the default
  `…dassiepay.net` name; the first reaches the front door, the second reaches nothing of ours.
- **The address form `https://<node ID>.kidgarten.localhost/pay/dsusd`.** Not tried: a `$` payment
  pointer, the default `…dassiepay.net`. `/.well-known/pay` answers in XRP on every node
  (*runtime observation*, `demo-network.md`), so a dollar collection must name `/pay/dsusd`.
- **A certificate.** The front door answers under the dev CA; the probe's client trusted
  `<state>/tls/ca.pem` (the front door's own certificate, nothing at d9; *source*,
  `../notes/demo-network.md`).
- **An uplink and a relay.** d9's `status`: uplink d5 "connected", relay "connected" at the front
  door ([`A-d9-status.txt`](s15dec-periphery-collector-logs/A-d9-status.txt)). Without the relay a
  node is 503 at its name (*source*, `../notes/front-doors.md`; not tried here).
- **The 443 forwarder: not for an outside client.** Steps 1 to 3b ran with the forwarder up and it
  logged **no** connection until step 3c (log
  [`A-fwd.txt`](s15dec-periphery-collector-logs/A-fwd.txt)): the probe's client connected to the
  front door's port itself. The forwarder is needed when a *periphery node is the client*: in 3c it
  passed two connections, one with the name of d9 (d8 resolving d9 and quoting) and one with d8's
  (*inference*: d9 fetching d8's keys). This is `s4-2b-periphery-names.md`'s finding, now seen
  in both directions. The harness's collector calls come from the orchestrator's own client, as in
  step 1.
- **No wallet login or consent at d9.** An incoming-payment grant needs none (as at d6 and d7).

## Where the money sits (runtime observation, books from `books.ts`)

Owner books and the uplink account, 1 USD = 1000000000. "Before" is the clean network after
start-up.

| Node | Before | After 2a (d8 → d9) | After all steps |
|---|---|---|---|
| d9 owner book, `hub-xrpl-testnet-dsusd+usd` | 98.000 | **99.000** (+1.000) | 100.000; two payer books of its own (`btp/3`, `btp/4`) at −1.000 each |
| d8 owner book, same ledger | 98.000 | 98.000; a payer book `btp/1` at **−1.000** | 99.000; `btp/1` −1.000 and `local/pay` −1.000 |
| d10 owner book, `hub-xrpl-testnet-xrp+xrp` | 98.000 | — | **99.999950973** (+1.999950973) |
| d5 owner books (both hubs, XRP and DSUSD) | unchanged | unchanged | unchanged |

- *Runtime observation:* the money arrives on the **receiving node's own** book on the hub
  ledger, as at a core node. d5 kept its owner books exactly
  (its fee and spread are 0 ppm in this network, `getPeerSettings`).
- *Runtime observation:* the uplink positions with d5 moved: d9's hub account balance went from
  97.324980 to 98.240145 USD after step 2, d8's from 97.324980 to 96.079868, and
  `status` at the end shows on d9 "credit 0.834905 USD, owes the node 0.218209 USD". They include
  holds and netting between d9 and d5 that I did not reconcile to the last digit. *Inference:*
  they are positions to be settled on the hub, not money lost: the owner books above add up (d8
  paid 1.000 ×2, received 1.000; d9 the mirror image).
- *Source (not run):* to take the 1 USD out of the hub a parent would withdraw from the hub
  account (`spec/areas/hubs.md`); no withdrawal was made.

## Cross-asset cost (runtime observation, one sample)

d9 sent 1.000000000 USD and d10 received 1.999950973 XRP. The dev rate is 2 XRP per USD
(*source*, `apps/dev/src/rates.ts`), so the conversion fell short of spot by 0.000049027 XRP,
**about 0.0025 %**. This is one 1 USD sample in the DSUSD → XRP direction on a clean network with
the peer fee and spread at 0 ppm; `s7-2-run-through.md` measured **+0.23 to
+0.26 %** for XRP → DSUSD at 25 USD, and 50 USD fails. *Inference:* the two are not comparable (other
direction, other size, d5's balance and the quote's headroom); the probe says d10 can receive from
a dollar payer, not what 25 USD costs. 25 USD in this direction was not run.

## What it decides for the scenarios (`../notes/scenario-ideas.md`)

| Scenario | Receiving role | After this probe |
|---|---|---|
| S1 birthday kitty, collector d8 | a parent's node receives from another parent | **receiver shown** at d8 (`/pay/dsusd`, from d9). Payers: d9 ✓; d10 (XRP → d8's DSUSD) is the mirror of 3b, *untested*; d8's own `/pay/xrp` converting on arrival, *untested* |
| S2 supply fund, collector d9 | a teacher's node receives from parents | **receiver shown** at d9 from d8 (2a, 3c); d10 (XRP) into d9's dollars *untested* (the school case, D4, is shown) |
| S3 parents → teacher → school | d9 receives, then d9 pays d6 | the **receive leg is shown**; the pay leg is D2's d9 → d6 (*runtime observation*, `s7-2-run-through.md`). The chain itself, with both collections in the harness, was **not run** |
| S4 two currencies | d9 (USD) and d7 (XRP) | USD → d10's XRP address shown (3b); d9 → d7 (DSUSD → XRP) and XRP → d9 *untested* |
| S5 association as treasurer | d7 pays the school | **unchanged**: needs d7 as a payer, *untested*; the fallback was not run |
| S6 split (school leg, teacher's gift leg) | d9 receives one leg | the **gift leg's receiver is shown**; the split's own handling is D3's (`s5-2-d3.md`) |

*Inference:* the one open question every parent- and teacher-collects scenario shared is answered
at the network level. What this probe did **not** exercise is the harness itself in the collector
role at d9 or d8: its incoming-payment creation, the payer's consent in a wallet, the read of the
collector's report, `Demo.payers/1`. They use the same Open Payments calls as steps 1 and 2b (the
harness's client) and D2 shows them at d6, so I expect them to work, but nobody has run it.

## What went wrong on the way

- The first draft of `receive.exs` had a syntax error (a line range cut a module); fixed before any
  request was sent.
- One shell step (`$R create …` with a command in a variable) ran nothing under zsh; the cross-asset
  and reverse payments were run again with a function. No payment was sent by the failed step.
- Nothing about the network or the nodes went wrong: no error line in the network log, no retry.

## Not covered

- A payment into d9 *by the orchestrator* with a consent in d9's own wallet (the collector side of a
  live demo), and a phone.
- Two incoming payments at one node from different payers at once; a collection of more than one
  obligation at d9.
- 25 USD cross-asset into a parent; the DSUSD → XRP conversion cost at scale.
- d7 as a payer (S5); d7 and d6 as payers at all.
- A restart of the network with d9 holding money (hub state starts from scratch on every start).
