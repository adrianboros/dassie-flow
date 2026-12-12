# S5.1 — The harness gaps found in D4: a way on after a failed payment, the rate, the waiting page

Date: 2026-12-12 · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with the three patches in
`../patches/` · `kidgarten-demo` from a fresh state directory, offset 27000, the port-443
forwarder · Harness `harness/orchestrator` with this change · the Claude desktop app's built-in
browser pane.

Labels: *source* (code, by path), *inference*, *runtime observation* (logs `s5-1-logs/gaps-*`,
screenshots `s5-1-screenshots/gaps-*`), *design choice*. Times UTC. Test money only.

The gaps are H2, H3 and H4 of [`s5-1-d4.md`](s5-1-d4.md#harness-findings). H2 is the same shape
as N2 of [`s4-3-gate.md`](s4-3-gate.md) (no way on after a refused or lapsed consent).

## Verdict

| # | Gap | Fixed by | On the network |
|---|---|---|---|
| H2 | After a payment that failed part-way, the family had no way to pay the rest; the attempt stayed active until its request expired (24 h) | *Ask my wallet for the rest* on the same attempt and request, whenever the attempt is still active and the wallet reported the payment failed, a consent was refused or lapsed, or the callback could not be used | **Shown and used:** 6.23 USD arrived, the payment failed at its deadline, the button asked for 18.767198892 USD, and the rest was paid into the same request: **paid 25.00 USD, one attempt** |
| H3 | Neither the wallet's consent nor the harness showed the price or the rate | `authorisePayment` returns the quote and the limit asked for (contract §6.1, optional fields); the screen shows "Your wallet quoted X for Y: R per unit. You approve up to L …" | **Shown:** "56.844458169 XRP for 25.00 USD: 2.2738 XRP per USD", and for the rest "37.967218763 XRP for 18.767198892 USD: 2.0231 XRP per USD" |
| H4 | The front door's waiting page did not move on by itself in the browser pane | **Not a defect of Dassie or the harness**: the pane itself refuses the page's status checks (below). The harness now tells the payer to use the wallet's "Back to …" link if the page does not move on | **Cause shown**; the hint is on screen |

## What was done

*Source* (`harness/orchestrator`):

- **H2.** `PayerLive` shows *Ask my wallet for the rest (due)* in three cases, each only while the
  attempt is active and has a request URL: the wallet reports the payment `failed`; the approval
  request lapsed with no answer (`consentExpiresAt` passed); or the callback failed
  (`continue_failed`, `submit_failed`, or a session the restarted harness no longer has). It
  calls `Flow.refresh/1`, then `Flow.authorise/2`, which already asks for what the attempt's
  request still expects (requested less received) on the **same** attempt and request, under a
  new authorisation. A new authorisation clears the earlier outgoing payment from the screen's
  diagnostics. Nothing in the domain changes: an active attempt may be authorised again
  (`Ledger.note_authorisation/3`), and one submission per authorisation still holds (R1).
- **H3.** `OpenPayments.authorise_payment/2` adds `quote` (`debitAmount`, `receiveAmount`) and
  `debitLimit` to its result. The contract's schema (`notes/adapter-contract.schema.json`) gains
  both as optional, §6.1 says what they are, and example `06-authorise.result.json` carries them.
  `OrchestratorWeb.UI.rate/1` formats the rate at each side's scale.
- **H4.** One sentence on the payer screen's first step (below).
- **Tests:** the rate formatter (scales that differ, zero receive), and the adapter's result with
  its quote and limit, validated against the schema. `mix test` 141 passed on five seeds, format
  and warnings-as-errors clean, the contract's examples all as expected with Ajv
  ([`gaps-checks.txt`](s5-1-logs/gaps-checks.txt)). The screens still have no LiveView tests
  (N4): H2's button and H3's line were checked on the network only.

## The run

*Runtime observation* ([`gaps-record.jsonl`](s5-1-logs/gaps-record.jsonl),
[`gaps-outgoing-1.json`](s5-1-logs/gaps-outgoing-1.json),
[`gaps-outgoing-2.json`](s5-1-logs/gaps-outgoing-2.json)):

1. **A payment that fails part-way, made on purpose.** d5 starts with 500 DSUSD (the patch). d5's
   owner paid 400 of them to d6, leaving it as the first D4 found it: about $100 of DSUSD, none on
   its owner book ([`gaps-drain.txt`](s5-1-logs/gaps-drain.txt)).
2. `/pay/o-trip-f03`, *Review and pay*. The screen: "Your wallet quoted **56.844458169 XRP for
   25.00 USD: 2.2738 XRP per USD**. You approve up to 62.528903986 XRP, a margin in case the rate
   moves; the payment debits only what it needs." ([`gaps-01-quote-shown.jpg`](s5-1-screenshots/gaps-01-quote-shown.jpg))
3. Approved in d10's wallet ("Up to XRP 62.52"). 13:56:29–14:06:29: 14.1 XRP sent, **6.232801108
   USD** arrived, then the curve outran the quote and the node failed the payment at its deadline,
   as in D4-H.
4. The screen: "Your wallet reports that this payment failed …" and **"Ask my wallet for the rest
   (18.767198892 USD)"**, "Pays what is still due into the same payment request; what already
   arrived counts." ([`gaps-02-ask-for-rest.jpg`](s5-1-screenshots/gaps-02-ask-for-rest.jpg))
5. d5 was given 400 DSUSD again by the fake ledger's issuer (a dev tool), so the rest could convert
   ([`gaps-mint.txt`](s5-1-logs/gaps-mint.txt)).
6. *Ask my wallet for the rest*: a new quote, "**37.967218763 XRP for 18.767198892 USD: 2.0231 XRP
   per USD**"; the consent asked for "Up to XRP 41.76 … They receive $ 18.76 … what this payment
   request still asks for". Approved.
7. 14:07:23–14:07:43: the second payment, `completed`, sent 37.658839522 XRP, delivered
   18.767198892 USD. d6's incoming payment: **received 25.000000000** of 25.000000000.
8. The screen: **paid**, 0.00 USD still to pay, the attempt `complete`, "payer's side: sent, sent
   37.658839522 XRP" ([`gaps-03-rest-paid.jpg`](s5-1-screenshots/gaps-03-rest-paid.jpg)).

The record has **one** `incoming_payment.create` and **two** `outgoing_payment.create`: the rest
went into the same request, as the button says. In all, 51.758839522 XRP paid 25 USD.

## H4: why the waiting page did not move on in this browser

*Runtime observation* ([`gaps-h4-waiting-page-requests.txt`](s5-1-logs/gaps-h4-waiting-page-requests.txt)):
the front door's waiting page loaded (200), and every one of its status checks,
`GET …/gnap/interact/<id>/<key>/state`, failed in the browser with
**`net::ERR_BLOCKED_BY_CLIENT`**, nine times across the approval. The port-443 forwarder logged no
connection for them: they never left the browser. *Inference:* the desktop app's built-in browser
pane blocks these requests itself (the error is the browser client's, not the network's or the
server's). The page is sandboxed, so its requests come from an opaque origin; that is the likely
trigger. Not confirmed. Safari let the same page move on in S4.3 with the CSP patch
([`s4-3-gate.md`](s4-3-gate.md)). Nothing to fix in Dassie or the harness. The harness's first
step now says: "If it does not move on (some built-in browsers block its status checks), use the
'Back to …' link your wallet shows once you approve: it does the same." The wallet's link carries
the same `hash` and `interact_ref` the waiting page would have sent (*runtime observation:* every
D4 run in this session came back by it and verified).

## Left

- A refused consent (N2's other half) and a lapsed one show the same button (*source*); neither was
  provoked on the network in this run.
- Details shows the payer-side figure of the latest payment only (37.66 XRP); the first payment's
  14.1 XRP is in the records, not on the screen.
- While a payment is sending, each 3-second tick now reads the incoming payment twice (the
  reconciliation and the H5 check): 914 `incoming_payment.get` and 455 `outgoing_payment.get` in
  this run's 11 minutes, most of them while the first payment hung until its deadline. Same family
  as N1 (terminal attempts read every 3 s).
