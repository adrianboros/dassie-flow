# S4.3 — Phase 4 gate: review, patches, clean start, and what is simulated

Date: 2026-12-12 · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with the three patches in
`../patches/` · SDK `open_payments_elixir` 1.0.1 · Harness reviewed at commit `9e6f4ff` (S4.2 and
S4.2b), then fixed in this session.

Labels: *source* (code or documentation, by path; Dassie paths are relative to its repository),
*inference*, *runtime observation* (this session's run: [`s4-3-d1.md`](s4-3-d1.md),
[`s4-3-d2.md`](s4-3-d2.md), [`s4-3-d10.md`](s4-3-d10.md), [`s4-3-f1-f4.md`](s4-3-f1-f4.md), logs in
[`s4-3-logs/`](s4-3-logs/)), *design choice*.

## Verdict

| Item | Result |
|---|---|
| D1 direct payment, periphery payer, from Safari on the simulator | **paid**, 10 XRP d10 → d7 |
| D2 first-milestone slice | **paid** 45 USD d8 → d6 (1 of 20); 19 reminders recorded and re-recorded, **not delivered** |
| D10 fundraiser | **paid** 20 XRP d10 → d7; progress 2 %, open, pledges apart |
| F1 expiry before approval | attempt **expired** on the node's signal; late approval made no payment; new request issued; **0 orphans** |
| F4 reconcile twice | totals, receipts and states **unchanged** |
| Review | 9 defects found and fixed (R1–R9; R1, R4 and R5 the ones that matter for money or honesty), 6 more recorded (N1–N6) |
| Patches | read and checked; the periphery switch is dev-only by construction, and weakens client identity if it were ever used outside dev (below) |
| Code review | `/code-review high` on the S4.2/S4.2b diff: 10 findings; 7 already fixed by this session, 3 more fixed, 1 rejected by the owner after escalation (below) |
| Checks | `mix test` 134 passed on five seeds after the code-review fixes (131 before them); format and warnings-as-errors clean (dev, test); `make check` clean |

## The code review (`/code-review` at level `high`)

Run at the owner's instruction, on the S4.2 and S4.2b diff (`51f5741..9e6f4ff`: `harness/orchestrator`,
the two patches, and the notes and evidence those sessions left). Level **`high`**: four
finder angles (line-by-line, removed behaviour, cross-file callers, CLAUDE.md conventions), no
separate verification pass, at most 10 findings. It ran **after** this session's own review and
fixes, so 7 of its 10 findings overlap with R1–R5 and with defects this session had already fixed.
It does not replace the review below, and the runs did not depend on it.

| # | Finding (code review) | Severity | Outcome |
|---|---|---|---|
| CR1 | Re-entry on `/finish` submits a second outgoing payment (`flow.ex`, `submit_payment`) | important | **fixed**: same as R1 |
| CR2 | Lost creations are never resolved by the running harness (`payments.ex`) | important | **fixed**: same as R4 |
| CR3 | Listing by `attemptId` reads only the first page (`open_payments.ex` `list_receiving_requests`; contract §5.3 says the adapter pages itself), so a lost creation could be judged absent while it exists on a later page, failed after expiry and its request orphaned | important | **fixed, new:** with `attemptId` the adapter follows `nextCursor` to the end; `providerTime` is the last page's. The fake server now pages. Test: an attempt on the third page of 2 is found after 3 list calls. *Not run on the network* (the run's wallets had at most 3 requests) |
| CR4 | Callback `hash` and `interact_ref` logged in clear | important | **fixed**: same as R3 |
| CR5 | A hash-only callback skips the adapter's hash check | important | **fixed**: same as R2 (Dassie refuses such a continuation itself) |
| CR6 | Any 401 on a continuation is reported as `consent_denied`, though Dassie's 401 `invalid_continuation` means a wrong reference or a grant already continued (`consent.rs`), and the adapter then emits a `denied` payer signal | nit | **fixed, new:** `invalid_continuation` → `invalid_input`, no `payer.authorisationChanged` event. Test with the fake's new `:invalid` answer. A real denial's answer on Dassie stays untested (G5, N3) |
| CR7 | A read reports the wallet address the adapter guessed (`wallet_of_url/2`), not the node's; d6 serves two wallet addresses on one resource server | nit | **fixed, new:** the observation takes the node's `walletAddress` first. Test: a second adapter that discovered `/pay/xrp` reads a USD request and reports the USD address (fails without the fix). *Runtime observation:* the node's `walletAddress` strings in this run's record equal the collections' wallets, so the run's matching is unchanged |
| CR8 | Simulated reminders shown as "sent" | nit | **fixed**: same as R5 |
| CR9 | A failed late callback shows "no detail" | nit | **fixed**: same as R6 |
| CR10 | `patches/front-door-consent-csp.patch` carries an AI co-author trailer; `CLAUDE.md`: "No AI co-author trailers" | nit | **fixed after escalation** (owner decision, 12 Dec, replacing the earlier "keep as filed"): the trailer line is removed from this repository's stored copy of the patch, so the copy follows `CLAUDE.md`. The commit on the upstream pull request is a separate matter and was not changed. Same as N5 |

Not in its report but noticed while running it (*source:* `open_payments.ex`): `create_receiving_request`
crashes on an `expiresAt` that is not RFC 3339 instead of answering `invalid_input`. The orchestrator
always sends a valid one, so this is recorded and not fixed. Checks after these fixes: `mix test` 134 passed on five seeds,
format and warnings-as-errors clean ([`s4-3-logs/checks-after-code-review.txt`](s4-3-logs/checks-after-code-review.txt)).

## The review: adapter and screens against the contract

### Defects found and fixed in this session

| # | Defect | Where | Fix and proof |
|---|---|---|---|
| R1 | **Re-entry submits a second payment.** `/finish` is a GET. On a second callback for the same authorisation (the waiting page *and* the wallet's "Back" link, or a reload), the adapter answered `approved` from the token it already held, without asking the node, and `Flow.finish` called `submit_payment` again. While the stream still ran, that re-read the open request and created a **second** quote and outgoing payment. *Inference from source:* Dassie would most likely refuse or cap it, since the grant's debit limit is a total and the incoming payment accepts nothing beyond its amount; the harness must not rely on that. | `provider/open_payments.ex` `submit_payment`; `flow.ex` `finish/1` | One submission per authorisation, claimed atomically in the adapter's state. A repeat returns the payment already made; a concurrent one is refused. An unknown outcome is never resubmitted (contract §6.3); a refusal that changed nothing frees it again. Tests: sequential re-entry, 4 concurrent submits, refusal then retry. *Runtime observation:* D2 had two `/finish` for one authorisation, and one outgoing payment was created. |
| R2 | **Callback verification could be skipped.** `continue_authorisation` verified the hash only when `interactRef` was present. A query with `hash` and no `interact_ref` was sent on as an unverified continuation. The schema forbids one without the other, but a browser query never meets the schema. *Source:* Dassie itself refuses a continuation without a reference for a grant that has a finish URI (`crates/dassie-node/src/open_payments/consent.rs`, lines 541–548, 401 `invalid_continuation`), so on Dassie this ended in a refusal, not a payment. The adapter's own check, which the contract asks of it (§6.2), was still skipped, and another provider might accept the poll. | `open_payments.ex` `do_continue` | Both or neither; one alone is `invalid_input`, and no continuation is sent. Test: both halves, the fake's log shows no `/gnap/continue`. |
| R3 | **Callback secrets in the log.** Phoenix logs request parameters; its default filter is `password` only. `interact_ref` and `hash` went to the harness log in clear. *Runtime observation:* found in the S4.2 run's local log, which is not in this repository. | `config/config.exs` | `filter_parameters` adds `hash`, `interact_ref`. Test via `Phoenix.Logger.filter_values/1`. *Runtime observation:* every `/finish` in this run logged `[FILTERED]` (`s4-3-logs/harness-finish-requests.txt`). |
| R4 | **A lost creation was never resolved.** `Payments.resolve_lost_creation/2` (P22) existed, but nothing in the running harness called it. A creation with an unknown outcome left its obligation `created`, which is an active attempt, **forever**: no other attempt possible, no reminder, and no screen to resolve it. | `payments.ex` `reconcile_collection/2`; `flow.ex` `refresh/1` | Reconciliation now resolves every `created`, `unknown` attempt of the collection by listing; the payer page's refresh does the same for its obligation. Test (fails without the fix): found → `open`; not found → stays `created` until after expiry, then `failed`. |
| R5 | **A simulated act shown as a real one.** The organiser screen said "Reminders sent to 19 families" and the button "Send"; the harness records reminders and delivers none. | `organiser_live.ex` | "Record N reminders"; "Reminders recorded for N families (not delivered: no message channel in this demo)"; the card says so before the button. *Runtime observation:* `d2-08` (before), `d2-09` (after). |
| R6 | **A failure hidden as "no detail".** After a late approval (F1) the callback failed with "the receiving request is expired", but the screen said "no detail": it read only the *active* attempt's diagnostics, and the attempt had ended. | `payer_live.ex` | The banner reads the latest attempt's diagnostics; a new payment clears an old banner. *Runtime observation:* `f1-03` (before), `f1-04` (after). Not unit-tested: the screens have no LiveView tests. |
| R7 | **A payer-side failure behind a reassuring line.** After submission, the screen kept "Approved and sent … waiting for the collector's wallet" even when the payer's own wallet reported the payment `failed`. | `payer_live.ex` | With an outgoing payment in `failed`, the screen says so, and that only the collector's wallet decides what arrived. *Untested* on the network (no failure was provoked) and not unit-tested. |
| R8 | **The clean start could not be reproduced from this repository.** The 443 forwarder was "session scaffolding", not committed (`as-built/s4-2b.md`). | `harness/dev-443-forwarder/` | `forward-443.ts` and its README: loopback clients only, SNI by Dassie's `readHello`, no TLS termination. Used for this run. |
| R9 | **A silent fallback in the runbook's path.** With `--dassie <binary>` and no `target/debug/examples/fake_ledger`, the dev server finds `kidgarten-demo` unavailable and starts `two-nodes` instead, with no error (*source:* `apps/dev/main.ts`, `environment.ts` `restoreScenario`, `scenarios.ts` `unavailable`; *runtime observation:* this session's first start, `s4-3-logs/network-false-start-two-nodes.log`). | `notes/running-the-dev-network.md` | "The demo network, from clean": build the fake ledger too, and check the first `starting` line. |

### Checked and found sound

- **Every operation, error and event** (contract §5–§8): the adapter's `translate/3` maps SDK error
  kinds and HTTP statuses onto the contract's codes, with `outcome: "unknown"` only for mutations
  (*source:* `open_payments.ex`). The adapter's 19 tests validate every request, result, error and
  event against `notes/adapter-contract.schema.json` (*runtime observation* of the tests).
- **The mapping onto attempt states** (contract §9): the domain applies observations
  (`Ledger.apply_observation/2`), never provider responses; payer events only permit
  `open → failed`, with a fresh `open` observation (`Ledger.fail_attempt/3`) (*source*).
- **Secrets never shown**: the recorded traffic (378 calls) was searched for unredacted access-token
  values, shared secrets, interaction references, hashes, nonces, finish values and interaction keys:
  **none** (*runtime observation*). The screens show attempt IDs, incoming-payment URLs and amounts,
  no token (*source:* `payer_live.ex`).
- **Idempotence of polling**: the payer page reads every 3 s, and the organiser and fundraiser
  reconcile on demand. F4 on the network left everything unchanged.
- **Expiry**: judged only from the node's report, never from the harness's clock (`expired_by_date?`
  takes the response's `Date`; reads use `methods`). *Runtime observation:* G3 confirmed in F1.
- **Partial payment**: seen live mid-stream. The organiser showed 28.50 of 45 USD received, f01 not
  paid (`d2-06`). The rules that follow (credited once, remainder due) are P3/P15/P18's tests; an
  expired partial was not run on the network (F3 is S5.2's).
- **A late payment**: cannot arrive at an expired Dassie request (*source:* `incoming.rs`, as
  `money-rules.md` §4 records). *Runtime observation:* after F1's late approval nothing was paid,
  and the node's own wallet said so.

### Do D1, D2 and D10 run through the domain rules the property tests cover?

**Yes.** Every money-moving path of the screens goes through the same functions as the property
tests:

| Screen act | Path | Property tests on the same functions |
|---|---|---|
| *Review and pay* | `Flow.start_payment` → `Payments.start_attempt` → `Ledger.reserve_attempt` (atomic, one active attempt) → `create_receiving_request` → `Ledger.record_creation_result` | P4, P5, P8, P14, P15, P22 |
| any refresh or *Check* | `Flow.refresh` / `Flow.reconcile` → `Payments.reconcile_*` → `Ledger.apply_observation` | P1, P2, P3, P6, P7, P9, P19, P21 |
| totals, paid, progress | `Totals.*`, computed at read time | P11, P12, P13, P16, P18 |
| reminders | `Payments.send_reminders` → re-read → `Ledger.reminder_eligible?` → `Ledger.record_reminder` | P20 |

- **Planted faults are compiled only in the test environment** (*source:* `planted_fault.ex`; the
  README records that a prod build lacks them). The dev server ran only the correct branches.
- **Not through the domain, by design:** the payer side (authorise, continue, submit, read the
  outgoing payment) is in `Flow` and the adapter. It moves no money in the ledger: its only domain
  input is a payer *signal* (permission to fail an `open` attempt). `Flow.authorise` reads the
  receipt to ask the wallet for what the request still expects, never more (contract §6.1).
- **No mock in a run claimed as real:** `Demo` starts the Open Payments adapter. The mock adapter and
  the fake server are in `test/` and `lib/orchestrator/provider/mock.ex`, used only by tests
  (*source*). The harness ran without `ORCH_FRONT_DOOR_PORT`, so its front-door traffic went through
  port 443 like the nodes' and Safari's (*runtime observation:* `forwarder-443.log`).

### Found and not fixed (recorded for the next sessions)

| # | Finding | Label | Suggestion |
|---|---|---|---|
| N1 | Once a payer page is open, every attempt of the obligation is read every 3 s, terminal ones included, for as long as the page stays open. P6 requires reading terminal attempts; nothing bounds the cadence. In F1 the expired request was read 23 times in about 37 s (10:53:20–10:53:57) by two open tabs. | runtime observation | read terminal attempts on reconcile only, or back off |
| N2 | **A refused or lapsed consent strands the family.** After `consent_denied` or `consent_lapsed` the screen shows the reason but no way on: *Ask my wallet again* appears only after `authorise_failed`, and nothing on the screens calls `Payments.give_up_attempt/2`. The attempt stays `open`, an active attempt, until its 24-hour expiry. After the 10-minute grant lapse with no answer, the steps stay as they were. | source (`payer_live.ex`, `flow.ex`) and inference | offer *Ask my wallet again* after a continue failure and after `consentExpiresAt`; wire *give up* for `open` attempts with a payer signal |
| N3 | How Dassie answers a continuation after a denial or a lapse is still untested (contract G5). The adapter maps 401 to `consent_denied` and 403/404/410 to `consent_lapsed`. | inference | deny once on the network (S5 or S6) |
| N4 | The screens have no LiveView tests: R6 and R7 are checked by the run and by compiling only. | source | a test helper that starts `Demo` with the mock adapter |
| N5 | `patches/front-door-consent-csp.patch` carries a `Co-Authored-By` AI trailer in its commit message: it is the text of the upstream pull request. This repository's own commits carry none (`CLAUDE.md`). | source | trailer removed from the stored copy (owner decision, 12 Dec); the upstream pull request's commit is unchanged |
| N6 | `o-trip-f03`'s live payer is the XRP parent for a DSUSD collection: a cross-asset payment (D4), not run here. | source (`fixtures/d2-school-trip.json`) | S5.1 |

## The two Dassie patches and the 443 forwarder

### `periphery-main-name.patch` (debug-build switch `DASSIE_DEV_MAIN_PUBLIC_NAME`)

- **What it changes** (*source:* the patch on `4b54d3b2`): `env.rs` reads the flag; a build without
  debug assertions **refuses to start** with it set (`dev_main_public_name`, unit test
  `the_main_public_name_is_a_dev_switch`). `open_payments/mod.rs` adds `PublicNames {names, main}`
  and `Names::with_main`: with the flag set, the first added name moves to the front of the list.
  `Names::main()` takes the first, so the node names itself by it to its owner (the wallet's payment
  pointer) and **as a client of other wallets** (`client.wallet_address`). A node with a hostname is
  untouched. The node still answers at its `dassiepay.net` name. `apps/dev/src/scenario/mod.ts`
  sets the flag for each periphery node whose relay is the scenario's own front door.
- **Why:** without it, the receiving node fetches the payer's key set at
  `<node ID>.dassiepay.net`, the public front door, which answers 503 for a node not connected to
  it, so the receiver refuses the grant request with 401 (`s4-2b-periphery-names.md`).
- **Does it weaken what a real node relies on?** In a dev build with the flag, yes, in one place.
  Other nodes check answers from `*.dassiepay.net` hosts as **signed by the node ID** in the name
  (`open_payments/client.rs`, `FrontDoorHost::of` and `signer`). A host elsewhere, such as
  `*.kidgarten.localhost`, is "taken as it comes" (*source:* the same file). With the switch, the
  receiving node therefore trusts the payer's client key set **as served by the scenario's front
  door**, without the node-key signature it would get from the default front door. A front door
  operator could substitute a client's keys and act as that client (*inference* from the source).
  In the demo, the front door and every node run on one machine from one dev scenario, so nothing
  real is exposed. In a release build the switch cannot be set (*source:* the refusal above), so a
  real node cannot fall into this. **Dev-only, as designed.** A real deployment would need either
  the default relay or an upstream design for a chosen main name (S4.2b's recommendation, and the
  drafted upstream issue).
- **Checked here:** it applies cleanly after `demo-scenario.patch` on `610efe75`, and with it d8, d9
  and d10 listed their `kidgarten.localhost` name first (*runtime observation:*
  `s4-3-logs/status-1.txt`). Its Rust tests and clippy were run by S4.2b, not again here.

### `front-door-consent-csp.patch`

- **What it changes** (*source:* the patch): the consent page's Content Security Policy is built
  for each answer: `connect-src 'self' https://<label>.<domain>`, the name the front door itself
  composed from the node ID or name and its configured domain. It is **not** taken from the
  request's `Host`, so a request cannot inject a source. A name that is not plain (letters, digits,
  `.`, `-`) gets `'self'` alone; a header that cannot be written falls back to `default-src 'none';
  sandbox`. The sandbox (`allow-scripts` only), the script and style hashes, `form-action`,
  `frame-ancestors` and `base-uri` are unchanged. One sentence is added to `spec/areas/http.md`.
- **Why:** in Safari, `'self'` in a sandboxed page matches nothing (its origin is opaque), so the
  waiting page's status checks were refused and it never moved on (`s4-2b-periphery-names.md`).
- **Does it weaken anything?** *Inference:* no. The page may now fetch from exactly the name it was
  served under, which is what `'self'` was meant to allow, and nothing else. It is independent of
  the demo and an upstream fix candidate.
- **Checked here** (*runtime observation*): in all three payments the waiting tab went to `/finish`
  by itself in Safari, with no manual step.

### The 443 forwarder (`harness/dev-443-forwarder/forward-443.ts`, new in this repository)

- **What it does** (*source:* the file): it listens on `[::]:443`, accepts loopback clients only,
  reads the ClientHello's server name with Dassie's `readHello`, and passes names under
  `.kidgarten.localhost` to `127.0.0.1:<front door port>`, unchanged. Everything else is closed. It
  holds no key or certificate and never terminates TLS.
- **Why:** the front door's names are served on the default port only, and Dassie's dev proxy
  cannot bind `127.0.0.1:443` unprivileged on macOS (`s4-2b-periphery-names.md`).
- **Dev-only:** a real front door listens on 443 itself (*source:* `resources/front-door/`, as S4.2b
  recorded).
- *Runtime observation:* it passed 20 connections and dropped none in this run (`s4-3-logs/forwarder-443.log`): the
  harness and the nodes reaching the parents' names, and Safari's waiting pages.

## The clean start

*Runtime observation*, the exact sequence of this run; the reusable form is in
`../notes/running-the-dev-network.md`, "The demo network, from clean":

1. A new Dassie worktree at `610efe75`; the three patches applied with `git am` in the
   `patches/README.md` order. Clean, no conflict.
2. `pnpm install --frozen-lockfile`, `node --run build:wasm`, `cargo build --bin dassie`,
   `cargo build --locked -p dassie-node --features testing --example fake_ledger`.
3. No Dassie, harness or forwarder process running. Ports 443, 4443, 29001–29010, 30005–30010 and
   34100–34300 free. **Port 443 was free** at the start of this session: on this machine a Docker
   container of another project has held it before (`s4-2-runs.md`). Nothing of another project
   was stopped here; if 443 is taken, its owner frees it.
4. A **new state directory**, `--scenario kidgarten-demo --port-offset 24000 --no-proxy --headless
   --no-watch --dassie <the patched binary>`. The first attempt started `two-nodes` (R9). It was
   stopped, its state removed, the fake ledger built, and the network restarted: `info starting
   kidgarten-demo from scratch`, then `is running` about 60 s later.
5. `node --run cli -- dN status` for d5–d10: hubs in sync, 4 of 4 validators answering, d5 with 5
   peers, the parents with `kidgarten.localhost` first and their relay connected.
6. The forwarder on 443 → 34300; the harness (`ORCH_OFFSET=24000`, `ORCH_TODAY=2026-12-17`, no
   `ORCH_FRONT_DOOR_PORT`); the simulator's trust of the dev CA.
7. **After the runs:** the dev server stopped by its `dev.pid` (it printed `stopping…`), then the
   forwarder and the harness. `pgrep` found no Dassie, fake ledger, forwarder or harness process,
   and none of the run's ports was listening.

## What the application simulates, and what the network performs

| Feature | Simulated by the application | Performed by the Dassie network | Label |
|---|---|---|---|
| Collections, collectors, family obligations, lines, discounts | **yes**: fixtures, in memory | — (the collector's *wallet address* is a real node's) | source (`fixtures/`, `Demo`) |
| Due dates, overdue, "today" | **yes**; "today" is set for the run (`ORCH_TODAY`) | — | source, design choice |
| Reminders | **yes, recorded only, never delivered** | — | runtime observation (R5) |
| One active attempt per family; second guardian refused | **yes** (atomic reservation) | — | source, test P4 |
| Fundraiser target and progress | target and percentage **yes** | the received amounts it sums | runtime observation (D10) |
| Pledges | **yes** (lines), never progress | — | source |
| Receipts (what arrived) | the receipt is the network's figure; the ledger keeps the latest level per URL | **yes**: the incoming payment's `receivedAmount`, `completed` | runtime observation |
| Totals, paid, family status | **yes**, computed from the network's receipts at read time | — | source, P16 |
| Payment request (incoming payment), its expiry | asks for the amount and expiry | **yes**: created, expired and read by the node's clock (G3) | runtime observation (F1) |
| Wallet discovery, payment pointers | — | **yes**, including the parents' names under the front door | runtime observation |
| Quote, fee and the debit amount | adds 10 % headroom to the grant limit (design choice) | **yes**: the payer's node quotes (debit about 1 % above the receive amount here) | runtime observation |
| Consent | the harness asks and returns the browser | **yes**: the owner approves in their own wallet; the front door's waiting page; the node signs the grant | runtime observation |
| Callback verification | **yes**: hash checked by the adapter (SDK) | the node computes the hash | source |
| Sending the payment (STREAM, ILP) | — | **yes**: payer node → (inferred) Kidgarten node d5 → collector node | runtime observation; route inference |
| Conversion between assets | — | would be, by d5 (D4); **not exercised**: all three payments were same-asset | — |
| Settlement between peers, hubs, the ledger | — | **not observed in this session**: payments ran on bilateral credit; settlement is D6 (S5) | — |
| Expiry before approval (F1) | the attempt's state follows the node | **yes**: the node stops accepting and says so | runtime observation |
| Duplicate notifications and re-reads (F4) | **yes**: levels by URL | the node reports the same level | runtime observation |
| The client's identity (`/client`, key set) | **yes**: served by the harness | the nodes fetch it to check signatures | source |
| Front door names on port 443 | the forwarder (dev scaffolding) | the front door and relay are Dassie's own | source |
| Persistence | **none**: the ledger is in memory and lost on restart | the nodes keep their state in their state directory | source |

## Checks

*Runtime observation* ([`s4-3-logs/checks.txt`](s4-3-logs/checks.txt)):
- `mix test --seed {0, 1, 42, 4242, 99999}`: 131 passed each time (31 properties, 100 tests; S4.2
  left 125, this session added 6).
- `mix format --check-formatted`: clean. `mix compile --force --warnings-as-errors`: clean in dev and
  test.
- `make check` (private-material check): clean (as-built record).
- Not run again here: Dassie's Rust tests and clippy on the patches (S4.2b ran them, Linux dev shell
  included).
