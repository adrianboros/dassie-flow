# S5.4 — Phase 5 gate: code review, D3–D7 twice from clean, open questions

Date: 2026-12-13 · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with
`../patches/demo-scenario.patch`, `periphery-main-name.patch` and `front-door-consent-csp.patch`
(applied in that order, in a worktree of its own) · `kidgarten-demo`, port offset 28000, a new
state directory per network, `DASSIE_LOG=debug`, the loopback forwarder 443 → front door ·
harness `harness/orchestrator` with the Open Payments adapter (`ORCH_PORT=4643`) · browser: the
Claude desktop app's built-in browser pane.

Labels: *source* (Dassie paths at the pin, or this repository's code by path), *inference*,
*runtime observation* (logs in [`s5-4-logs/`](s5-4-logs/), one folder per network: `A`, `B`, `C`;
times UTC). Test money on Dassie's fake XRP Ledger only. Every run was on a local network; no public
testnet run (owner decision).

## Verdict

| Scenario | Network A (clean) | Network B (clean) | Result |
|---|---|---|---|
| D3 split, one leg failed | paid 30.00 of 30.00; gift leg expired, stale approval refused, replacement paid | the same; the replacement paid from the Kidgarten node | **passed twice** |
| D4 cross-asset, 25 USD | paid: 50.130016 XRP for 25.000 USD, 27.1 s | paid: 50.130308 XRP, 27.1 s; a second 25 USD right after paid too (50.385508 XRP) | **passed twice** |
| D5 routing fee 1 % on d5 | 1.000000001 USD delivered, d5 `revenue/fees` +0.010101010 USD | identical | **passed twice** |
| D6 settlement over hubs | 15 payments completed; 102 settlements; d10 deposit 31.603 XRP; d7 withdrew twice | 15 completed; 95 settlements; d10 deposit 31.503; d7 withdrew twice | **passed twice** (and once more on C with the XRP Ledger side) |
| D7 front door | 31 probe requests as in S5.3, 18 signatures verified; SDK resolved 5 of 5 | the same | **passed twice** |

**The amount the demo can safely use for D4 is 25 USD per payment** (*inference* from runtime
observations): a single 50 USD payment failed on network A after a 25 USD one (48.31 USD
delivered) and on network C as the first conversion of a fresh balanced network (49.40 USD
delivered). Both failed the way S5.1's D4-H did: the receiver refused later packets with F99 and the
payer's node ended the payment at its deadline (details under D4).

## 1. `/code-review high` (run first, on the diff since the S4.3 gate)

Scope: `cee30b4..` plus the uncommitted S5.2 work, in `harness/`, `notes/` and `patches/`
(`/code-review high`, the level the gate rule names). It reported nine findings; each is listed
with what became of it.

| # | Finding | Severity | Outcome |
|---|---|---|---|
| R1 | `/pay/:oid?leg=<unknown>` crashed the payer screen: `leg_view/2` did `Map.fetch!(view.legs, leg)` for any `?leg=` value, including a leg on an obligation that is not split | important | **fixed**: `known_leg/2` keeps only a leg the collection has; a wrong one shows the picker or the whole amount. Test "a leg the obligation does not have does not fail the page" |
| R2 | In a split the payer mode switch dropped `leg` and the leg picker dropped `payer=core`, so a leg could not be paid from the Kidgarten node | important | **fixed**: one `PayerLive.pay_path/4` builds every link and the wallet-return redirect, keeping both. Test "switching the payer mode keeps the leg…"; on network B the gift leg was paid from d5 and came back to `?returned=ok&leg=gift&payer=core` |
| R3 | *Ask my wallet for the rest* authorised from stale socket state after its refresh, without checking the attempt was still active or still expected money | important | **fixed**: after the refresh it re-reads the active attempt of (obligation, leg) and asks only if it is the same attempt and its request still expects money. Test "asking again is refused once the attempt's request has what it asked for" |
| R4 | The organiser's row never showed "payment started" or "arriving" for a split: it looked up the active attempt with leg `nil` | important | **fixed**: any leg's active attempt. Test "the organiser's row shows a leg's payment in progress"; on network A the row read "payment started" while the gift attempt was open |
| R5 | A leg owed nothing (waived to 0) showed a "Review and pay 0.00" button | nit | **fixed**: a leg with nothing outstanding is `paid` |
| R6 | `settled_by_receiver` marks a payer's outgoing payment `sent` when its receiver reached its amount, even if another payment of the same attempt filled it | nit | **rejected, documented**: the payer's state is a diagnostic only, and money is learned from the receiver (contract §6.4); the limitation is now said in the code comment |
| R7 | `harness/s5-2-tools/snap.sh` called a scratch folder outside the repository | nit | **fixed**: it resolves `ctl.sh` and `snap.exs` beside itself |
| R8 | Three S5.2 tools were Python, against `CLAUDE.md` "Reusable outputs are TypeScript or language-neutral" | nit | **fixed**: `d6an.ts`, `hev.ts`, `summ.ts` replace them; `d6an.ts` reproduces `s5-2-logs/d6-d6-hub-analysis.txt` byte for byte from `d6-hub-events.jsonl.gz` |
| R9 | The leg picker and the leg-scoped flow had no tests | nit | **fixed**: seven LiveView tests in `harness/orchestrator/test/orchestrator_web/live/payer_legs_test.exs` (the seeded demo against the mock provider) |

**The tests catch the faults** (*runtime observation*, `mix test`): each fix was undone in turn and
the new tests run. Undoing R1, R2 (either half), R4 or the leg in the return redirect failed one
test each. Undoing R3's whole recheck failed the "asking again" test. Undoing only its "still
expects money" clause did not, because the attempt was already no longer active. `mix format`,
`compile --warnings-as-errors` and `mix test`: 148 passed (31 properties, 117 tests) on seeds 1,
3, 9, 42, 777, 2026.

## 2. The gate's own review

### Code, beyond `/code-review`

- **G1 — S5.2's Q17 fixed** (*runtime observation* and test): in a leg view the line now shows the
  leg's share, "Trip seat plus gift (the school part of 30.00 XRP)  25.00 XRP", not 30.00.
- **G2 — `xrpl.ts`'s usage comment was wrong**: it offered `--all`, which the code does not have;
  it takes comma-separated accounts, with `FOLLOW=1` to follow counterparties. This gate's D6 runs on
  A and B called it with `--all`, so their XRP Ledger listing is missing (below). The comment and the
  tools' README are corrected; network C used the right form.
- **G3 — the front door's waiting page still does not move on in the built-in browser pane**
  (S5.1's H4; *runtime observation*, network B): after the approval it stayed at "Waiting for the
  owner to decide…" with `net::ERR_BLOCKED_BY_CLIENT` in the console; the wallet's "Back to
  localhost:4643" link did the same job, as the screen's hint says.
- Reviewed with no finding: the S5.1 `routes.ts` paging, the S5.1 books scripts, the S5.3 verifier
  (`verify.ts`: it fails closed on a second signature label, a missing component, a bad digest, a
  foreign key or an out-of-range `created`).

### Evidence labels (Phase 5)

| File | Claim | Was | Now |
|---|---|---|---|
| `s5-2-d6.md` | "the default credit 7.5 P" | presented as *source* | **corrected**: 7.5 P is the spec's *least* default credit. A hold is funded as if extending the default credit of 11 P, at most half the way down to the trigger: 4.75 P (`spec/areas/settlement.md`, thresholds table). The start-up settlements of 0.475 XRP are exactly 4.75 P (*source*), which the first version left unexplained |
| `s5-2-d6.md` | request sizing "of the order of the credit it keeps (7.5 P)" | *inference* on a wrong premise | rewritten on the spec's rule ("The default credit sizes a request"); the per-request sizing stays *untested* |
| `s5-2-f3.md` | "submit quotes the receive amount the grant was made for" | *inference* | **source**: `open_payments.ex`, `submit_payment`, `"receiveAmount" => auth.receive_amount` |
| `as-built/s5-2.md` | "the school wallet … is reached through the DSUSD hub" | *runtime observation* | split: d5's conversion is the observation; the DSUSD path is *inference* from it and the topology (now also observed at d6: Q16) |

The rest of Phase 5 was read against its logs and Dassie's spec: the `s5-1-*` files, `s5-3-d7.md`,
`notes/node-economics.md` and `notes/front-doors.md`. Their labels hold. `node-economics.md`'s
inference "one payment can be about 5 % of the node's value before a 1 % margin is used up" now
has a run against it: 2.5 % passed, 5 % failed (D4 below).

## 3. The runs

Three networks, each from a new state directory: **A** and **B** for the two passes of D3–D7, and
**C** only to try 50 USD as a first conversion and to read the XRP Ledger side of D6.
On each, the dev server reported `starting kidgarten-demo from scratch` and `kidgarten-demo is
running`, d10 showed its front door name first, `Relay … connected` and `4 of 4 validators
answering`, and a 0.1 XRP probe from d10 to d7 paid before anything else (that probe is not part of
D6's count). Order on A and B: D6 first (hubs at their opening balances), then D7, D4, D3, D5.

### D3 — split, one leg failed on purpose

Obligation `o-d3-a` (30.00 XRP: school 25.00 to d6 `/pay/xrp`, gift 5.00 to d7 `/pay/xrp`), payer
d10 (periphery, XRP). Call records reduced in `A/` and `B/d3-calls-summary.txt`; snapshots
`d3-0*.txt`.

| Step | A | B |
|---|---|---|
| gift attempt started, left unapproved (150 s request) | 20:15:29 | 20:24:27 |
| school leg from the screen (`/pay/o-d3-a?leg=school`): quoted, approved in d10's wallet, back to `?returned=ok&leg=school` | quoted 25.638643 for 25 (1.0255 XRP per XRP); outgoing 20:16:20; received 25.00 at 20:16:35 | quoted 25.512652 (1.0205); outgoing 20:24:58; received 25.00 at 20:25:13 |
| organiser while the gift was open | row "payment started", gift 5.00 still due, school paid | — |
| gift read `expired`, nothing received; school unchanged | after 20:17:59 | after 20:26:57 |
| stale gift approval (the wallet said "Nothing: this payment request accepts no more money") | 20:18:22 `grant.continue` 200, then only a read of the expired request; screen "The approval could not be used: the receiving request is expired (invalid_input)"; no quote, no payment | the same at 20:27:18 |
| replacement gift attempt, asked the whole 5.00 | from d10, quoted 5.050505 (1.0101); received 5.00 at 20:18:50 | from the Kidgarten node d5 (`?leg=gift&payer=core`), consent in d5's wallet; received 5.00 at 20:27:45 |
| end | `paid`, 30.00 of 30.00 | `paid`, 30.00 of 30.00 |

The legs stood apart throughout (money rules §5): the expiry of one changed nothing on the other,
the replacement asked what was still due on its own leg, and the obligation was paid only when
both legs were (*runtime observation*, both runs).

### D4 — a parent's XRP to the school's DSUSD

Owner RPC from d10 (`harness/s5-1-books/run.sh`: books before and after, the payment, the route)
to `https://d6.localhost:33006/pay/dsusd` from `hub-xrpl-testnet-xrp+xrp`; Dassie's default charges
on d5 (fee 0, spread 0, `k` 5 %).

| Network | Payment | Quote (debit) | Sent | Delivered | Time | Result |
|---|---|---|---|---|---|---|
| A | 25 USD, first | 50.509192 | 50.130016 | 25.000000 | 27.1 s | completed |
| A | 50 USD, after the 25 | 101.528914 | 97.600000 | 48.309284 | deadline | **failed**: "the payment ran out of time: the payment's packets kept failing, some arriving short of its rate" |
| B | 25 USD, first | 50.509192 | 50.130308 | 25.000000 | 27.1 s | completed |
| B | 25 USD, right after | 50.764457 | 50.385507 | 25.000000 | 27.1 s | completed |
| C | 50 USD, first conversion | 101.018385 | 99.300000 | 49.398254 | deadline | **failed**, the same reason |

Route of every completed packet: d10 → d5 (XRP hub) → d6 (DSUSD hub), d5 converting. The failed
payments' later packets were refused **F99 at d6** (290 on A and 290 on C) and **T04 at d5**. The
receiver kept what arrived: d6's incoming payment read 48.309 and 49.398 of 50 (*runtime
observation*, `A/d4-50.txt`, `C/d4-50-first.txt` and the `*-end.txt` files).
*Inference:* as in S5.1, the quote is linear in the amount and never prices the payment's own push
on d5's curve, so past about 2.5 % of d5's value (about $1,000 here) the rate leaves the quote's 1 %
margin before the end.

### D5 — the Kidgarten node forwards with a fee

d5's peer settings read (fee 0), then set to `connectorFeePpm` 10,000 with the rest unchanged; d8
paid d6 1 USD over the DSUSD hub. On both networks: debit quoted 1.020304051, sent 1.010101011,
delivered 1.000000001 USD in 1.05 s, d5 `hub-xrpl-testnet-dsusd+usd:revenue/fees` **0.010101010
USD**, route d8 → d5 → d6 (12 packets) (`A/` and `B/d5-1.txt`), identical to S5.1.

### D6 — settlement over the hubs

`d6.sh` (in the gate's scratch folder; the same steps as S5.2: the hub event recorder, 14 payments
of 0.1 XRP, then one of 30 XRP from d10 to d7, books before and after, `d6an.ts`).

| | A | B | C |
|---|---|---|---|
| payments completed | 15 of 15 | 15 of 15 | 15 of 15 |
| the 30 XRP payment | 20.1 s | 20.1 s | 20.1 s |
| hold fundings (settlements) by d10 / d5 | 54 / 48 | 54 / 41 | 53 / 41 |
| d10's own deposit, at the 30 XRP payment's start | 31.603091 | 31.503071 | 29.222294 |
| d7's withdrawals | 10.499640, 12.699270 | 10.799610, 11.799340 | 10.499620, 10.099370, 10.899330 |
| d10's hub balance, low / high (floor 90, ceiling 110) | 94.93 / 124.11 | 96.09 / 124.58 | 96.42 / 122.76 |
| d7's, low / high | 97.52 / 110.02 | 97.29 / 108.89 | 97.09 / 107.99 |
| below the floor | never | never | never |

On every network d10 stood above the ceiling for about 10 s after its deposit and started no
withdrawal. d7 withdrew back toward 100, the target, near the ceiling. "One move at a time" held:
no two moves overlap on one hub. This is the picture S5.2 recorded (*runtime observation*,
`*/d6-hub-analysis.txt`, `*/hub-events.jsonl.gz`); S5.2's *source* reading of it, from
`spec/areas/hubs.md` "Near a generous target", stands.

**The XRP Ledger side** (network C, `C/xrpl-all.jsonl`): every move above is one XRP Ledger
transaction of the same amount, all `tesSUCCESS`: the deposit at ledger 5001248 (d10's account →
the escrow, fee 10 drops) and the withdrawals at 5001254, 5001260 and 5001268 (escrow → d7, fee 340
drops each). On A and B the listing failed (G2); their moves reached `done`, which the node marks
only once an agreed state of the hub account shows the move's value (*source:* `spec/areas/hubs.md`,
"One move at a time").

### D7 — the front door

`probe.ts` with `plan-run1.json` and `resolve.exs` from `harness/s5-3-front-door/`, as in S5.3. On
A and B each of the 31 probe requests had the same status and verdict as in S5.3's
`probe-run1.jsonl`: 18 answers verified against the node of the host's label, refusals included.
The deliberate wrong-node check (d10's answer against d9's ID) failed as it should. The front
door's own answers were unsigned: its root and consent pages, its 404 for the wallet, owner API,
owner RPC, discovery and `/quic` paths under a node's name, unknown labels and names, 503 for d5
(not relayed), and 421 outside its domain. The Open Payments Elixir SDK 1.0.1 resolved all five parent addresses and their key
sets (`A/` and `B/d7-probe.jsonl`, `d7-sdk-resolve.jsonl`). The tamper modes were not repeated;
S5.3 recorded them.

## 4. The open questions of S5.2 (Q13–Q17)

Decided in [`../harness/OPEN_QUESTIONS.md`](../harness/OPEN_QUESTIONS.md), "Decided at the S5.4
gate". In short:

- **Q13 goes to the owner** (it would change what an approval authorises), below.
- **Q14:** no "pay both" step. Each leg is its own payment and consent; Dassie's consent names one
  payment request.
- **Q15:** closed. A late approval of an expired leg was refused before any quote, twice.
- **Q16:** fixture fixed. The school's XRP address reports XRP, but an XRP payment to it is
  converted at d5 and again at d6. d6 books `xrpl-testnet-xrp+xrp:expenses/fx` 25 XRP and
  `hub-xrpl-testnet-dsusd+usd:revenue/fx` 12.5 USD, and the school leg is quoted 2 % dearer than the
  gift leg (*runtime observation*, `A/` and `B/books-after-d3.txt`). This agrees with
  `notes/demo-network.md` ("d6 converts the DSUSD it gets into XRP at spot", from S3.2).
  `fixtures/directory.json` and `notes/fixtures.md` say so now; the fixtures validate and replay.
- **Q17:** fixed (G1).

### Question for the owner (Q13)

> A parent's approval was made for a whole request of 10.00. A partial payment of 4.00 then arrived
> from elsewhere, and the parent approved afterwards. The wallet's consent already showed "6.00 …
> what this payment request still asks for". Today the harness quotes the 10.00 the grant was made
> for, Dassie refuses it, nothing moves, and the screen offers *Ask my wallet for the rest*, a new
> approval for 6.00. **Should the adapter instead quote what the request still expects at the moment
> of submitting, under the approval already given?** That spends an approval on less than it was
> asked for; it never spends more.

The gate takes no side: the current behaviour is safe and stays until the owner decides.

## 5. Capability status

dassie-flow's own status table, with the demo scenarios' state after Phase 5, is
[`../notes/capabilities.md`](../notes/capabilities.md). It is built from this repository's evidence
only.

## What this does not show

- Every run was on the fake XRP Ledger, on one machine, at one offset. The hubs' validators were
  never stopped.
- F3 and the tamper modes were not repeated (they are not D3–D7); S5.2 and S5.3 recorded them.
- Screens are recorded as page text and call records; no screenshot was saved.
- Three or more 25 USD cross-asset payments in a row were not tried.

All three networks, the forwarder, the harness and the recorders were stopped after their runs, and
port 443 was left free.
