# Orchestrator (harness)

A Phoenix LiveView application holding the domain of the demo orchestrator: collections,
contribution obligations, payment attempts and settlement records, the state machines that move
them, reconciliation from the receiving side, and a payment provider behaviour with a mock
adapter. It implements [`../../notes/money-rules.md`](../../notes/money-rules.md) and the adapter
contract [`../../notes/adapter-contract.md`](../../notes/adapter-contract.md), and seeds from
[`../../fixtures/`](../../fixtures/). Since S4.2 it also has an Open Payments adapter
(`lib/orchestrator/provider/open_payments.ex`, on the `open_payments_elixir` SDK 1.0.1 from Hex)
and phone-first screens (below). Without `ORCH_DEMO` set nothing here talks to a network: the
tests use the mock adapter and a fake Open Payments server.

The questions the first build found in the rules, and their answers:
[`../OPEN_QUESTIONS.md`](../OPEN_QUESTIONS.md). None is open.

## Running

Elixir 1.20 / OTP 29 (the versions it was built with). From this folder:

```sh
mix deps.get
mix test                              # the domain's tests, property tests included
mix format --check-formatted
mix compile --warnings-as-errors
```

## Layout

| Path | What |
|---|---|
| `lib/orchestrator/domain/collection.ex` | Collection: collector or legs, asset, schedule options, `draft → open → closed`, wallets fixed at open |
| `lib/orchestrator/domain/contribution_obligation.ex` | ContributionObligation: lines, schedule, waivers, adjustments; stored `draft`, `open`, `cancelled` (`paid` is computed) |
| `lib/orchestrator/domain/payment_attempt.ex` | PaymentAttempt: `created`, `open`, `receiving` (active); `complete`, `expired`, `failed` (terminal) |
| `lib/orchestrator/domain/settlement_record.ex` | SettlementRecord: the receipt, one per incoming-payment URL, a level that never goes down; unmatched when no attempt claims it |
| `lib/orchestrator/domain/observation.ex` | The contract's observation in Elixir types |
| `lib/orchestrator/domain/schedule.ex` | Scheduled amounts from an option, the signup setting, oldest-first filling |
| `lib/orchestrator/domain/totals.ex` | owed, received, applied, excess, outstanding, due now, progress: recomputed on every call |
| `lib/orchestrator/domain/ledger.ex` | Every act as a pure function: the state machines, reconciliation, lost creations, payer signals, matching, reminders |
| `lib/orchestrator/store.ex` | One process holding the ledger; each act is one atomic call |
| `lib/orchestrator/payments.ex` | Acts that call the adapter: open, start an attempt, reconcile, resolve a lost creation, apply events, give up, remind |
| `lib/orchestrator/provider.ex` | The adapter contract as a behaviour, with the contract's message envelopes |
| `lib/orchestrator/provider/mock.ex` | A mock adapter with its own clock, for tests and fixture replays; keeps every message it sends and receives |
| `lib/orchestrator/fixtures.ex` | Loads `fixtures/*.json` unchanged and seeds a ledger from them |
| `lib/orchestrator/planted_fault.ex` | The planted-fault switch used by the property tests |

## How the rules map onto the code

Each statement is labelled: *source* (a file in this repository, by path), *design choice* (made
here, open to challenge), or *runtime observation* (of this project's tests).

- The four objects are those of `money-rules.md` §1, named `Collection → ContributionObligation →
  PaymentAttempt → SettlementRecord`; "receipt" in the rules is `SettlementRecord` here (*design
  choice*).
- Nothing stores a total: `Totals` computes every amount from lines, waivers, adjustments and
  receipts each time (*source:* `money-rules.md` §1).
- The store is one process holding one immutable ledger; every act is a single call, so the
  one-active-attempt check and the insert are one step (*source:* §4; the in-memory store is a
  *design choice*, nothing is persisted yet).
- An observation from any source (create, read, list or close result, or an observed event) is
  applied by `Ledger.apply_observation/2` the same way (*source:* contract §8, §9).
- The lost-creation rule (G1, decided 8 Dec) is `Ledger.resolve_lost_creation/4`, judged by the
  list result's `providerTime` (contract §5.3; none means no resolution); a request closed
  early makes its attempt `complete` (decided 8 Dec) through the `completed` status (*source:*
  `money-rules.md` §4).
- `open → failed` needs a recorded payer signal and a fresh `open` observation taken after it
  (`Ledger.fail_attempt/3`); a `receiving` attempt is never failed (*source:* contract §9).
- Expiry is learned only from the provider's report, never from the orchestrator's clock
  (*source:* §4); the mock judges expiry on its own clock as the provider would.

## Property tests and planted faults

Every property P1–P22 of `money-rules.md` §6 has a StreamData property test under
`test/orchestrator/properties/`, and for each a test that switches on its planted fault and
requires the property test to fail. The faults are written next to the correct code with the
`planted/2` macro (`lib/orchestrator/planted_fault.ex`), which compiles them in **only in the test
environment** (`config :orchestrator, planted_faults: true` in `config/test.exs`); in dev and prod
builds only the correct branch is compiled (*runtime observation:* in a prod build
`PlantedFault.enabled?()` is false and the test-only `Ledger.insert_attempt_unchecked/4` does not
exist).

| Property | Test file | Planted fault (switch) |
|---|---|---|
| P1 | `reconciliation_test.exs` | add the read to the stored amount (`:p1_add_instead_of_set`) |
| P2 | `reconciliation_test.exs` (also two concurrent workers) | key receipts by URL and read time (`:p2_key_by_url_and_time`) |
| P3 | `reconciliation_test.exs` | mark paid on any receipt (`:p3_paid_on_any_receipt`); *or* outstanding as owed − requested (`:p3_outstanding_from_requested`) |
| P4 | `attempts_test.exs` (N concurrent guardians) | check, then insert, as two store calls (`:p4_check_then_insert`) |
| P5 | `attempts_test.exs` (through the mock) | delete the attempt on expiry (`:p5_delete_on_expiry`); *or* create the incoming payment before the attempt row (`:p5_create_before_row`) |
| P6 | `reconciliation_test.exs` | skip reads of terminal attempts (`:p6_skip_terminal`) |
| P7 | `reconciliation_test.exs` | no cap on applied (`:p7_no_cap`) |
| P8 | `attempts_test.exs`; the split part in `owner_decisions_test.exs` | refuse creation when overdue (`:p8_refuse_when_overdue`); *or* stop reconciling closed collections (`:p8_stop_reconciling_closed`); for a cancelled split's legs, take a leg's due amount from the whole obligation (`:p8_leg_due_from_whole_obligation`) |
| P9 | `collections_test.exs` | match receipts by amount and time (`:p9_match_by_amount_and_time`) |
| P10 | `obligations_test.exs` | prepend a signup instalment (`:p10_prepend_signup_instalment`); for waivers, reduce the earliest amounts (`:p10_waiver_reduces_earliest`); for upward adjustments, add to the earliest amount (`:p10_raise_earliest`) |
| P11 | `collections_test.exs` | apply a leg's receipt to every leg (`:p11_leg_receipt_to_whole_obligation`) |
| P12 | `collections_test.exs` | count pledges as progress (`:p12_pledges_as_progress`); *or* close at the target (`:p12_close_at_target`); *or* cap progress at applied (`:p12_cap_progress_at_applied`) |
| P13 | `obligations_test.exs` | paid only if owed > 0 (`:p13_paid_needs_owed`); *or* a waiver as a receipt (`:p13_waiver_as_receipt`) |
| P14 | `collections_test.exs` | change the collector of an open collection (`:p14_collector_change_after_open`) |
| P15 | `attempts_test.exs` | request owed on every attempt (`:p15_request_owed`) |
| P16 | `obligations_test.exs` | cache applied at the first receipt (`:p16_cache_applied`) |
| P17 | `obligations_test.exs` | edit lines after issue without a record (`:p17_edit_after_issue`) |
| P18 | `obligations_test.exs` | fill the newest scheduled amount first (`:p18_fill_newest_first`) |
| P19 | `reconciliation_test.exs` | drop receipts no attempt claims (`:p19_drop_unmatched`) |
| P20 | `obligations_test.exs` (through the mock) | send from the list computed when shown (`:p20_send_from_shown_list`) |
| P21 | `reconciliation_test.exs` | replace with any value read (`:p21_replace_with_any_value`) |
| P22 | `attempts_test.exs` | any empty list proves non-creation (`:p22_any_empty_list_fails`) |

Every fault §6 lists is planted, the alternatives ("*Or:*") included. A planted fault counts as
caught only when an **assertion** of its property test fails; a test that crashes for another
reason does not count (`Test.Model.assert_fault_caught/2`). Several properties also check that
their generated cases reach the states that matter (`Test.Model.assert_reached/2`), for example
that P22's lists fall before, inside and after the window, and that P13 reaches an unpaid
obligation waived to zero.

To plant one fault for the whole suite and see every test that catches it:

```sh
PLANTED_FAULT=p7_no_cap mix test
```

The owner's decisions of 8 Dec are tested in `test/orchestrator/owner_decisions_test.exs`, the
failure cases F1, F3 and F4 end to end in `test/orchestrator/failure_cases_test.exs`, and the
domain gate's own faults in `test/orchestrator/gate_test.exs`.

## The adapter contract

`Orchestrator.Provider` has one callback per operation of the contract, each taking the
contract's `input` and returning `{:ok, output}` or `{:error, error}` in the contract's JSON shape,
plus `drain_events/1` for the event queue (*source:* contract §2). `test/orchestrator/adapter_schema_test.exs`
validates every message the mock produces against `notes/adapter-contract.schema.json` with JSV
(draft 2020-12, formats asserted), after checking that the validator accepts the contract's 33
examples and rejects its 7 invalid ones: a worked scenario covering all ten operations, every
observation status and every event type, and a property test over random operation sequences.

## The Open Payments adapter

`Orchestrator.Provider.OpenPayments` implements the contract on `open_payments_elixir` 1.0.1
(Hex). Labels: *design choice* unless marked.

- **Wallet discovery** uses `allow_wallet_address_port: true`: the dev network's nodes listen on
  high ports, and the SDK refuses a wallet address with a port otherwise (*source:* the SDK's
  `Client.new_public/1` documentation says to use the option only for development or staging
  servers not on port 443). A production deployment would leave it off.
- **Receiving:** one incoming-payment grant per wallet address (create, read, list, complete),
  kept and renewed when it nearly runs out; the attempt identifier travels in `metadata`.
- **Paying:** a quote is taken first under a quote-only grant (Dassie gives that without an
  owner); the interactive grant then carries a **debit limit** of the quote's debit plus 10 %
  (*source:* Dassie refuses a receive limit alone; the SDK refuses debit and receive together).
  The adapter adds `authorisation=<id>` to the finish URI so the callback finds its session, and
  verifies the callback hash with the SDK's default (`:auto`) before continuing the grant.
- **Nothing is replayed.** A mutation that gets no complete answer reports `outcome: "unknown"`;
  the domain's lost-creation rule resolves it by listing, which every reconciliation of the
  collection, and the payer page's refresh, now does (S4.3).
- **One submission per authorisation** (S4.3): a second callback or a reload gets the payment
  already made, never a second one; a callback must carry both `interact_ref` and `hash`, or
  neither. The callback's `hash` and `interact_ref` are filtered from the logs (`config/config.exs`).
- **Transport** (`provider/open_payments/transport.ex`) is a Req adapter that routes a front-door
  name on port 443 to the front door's port when no proxy holds 443, keeps the `Date` header (the
  list's `providerTime`), and can record every call with secrets redacted (`ORCH_RECORD`).
- **Tests:** `test/orchestrator/open_payments_adapter_test.exs` drives the real SDK against
  `test/support/fake_open_payments.ex`, whose answers have the shapes the nodes gave in the S4.2
  run, and validates every request, result, error and event against the contract's schema.

## The screens

Phone-first LiveView, one visual style, no external assets. Routes: `/` (the demo's collections),
`/organiser/:collection` (family totals, reminders), `/pay/:obligation` (review, approve in the
wallet, return), `/progress/:collection` (a fundraiser's progress). `/finish` is the grant's
callback; `/client` and `/client/jwks.json` are the harness's client identity, which the nodes
fetch to verify its signatures, so the harness serves HTTPS (a local development certificate).
A payer on a periphery node does the two-tab flow (the front door's waiting page, the wallet at
the node's own port, a passphrase login, back); a core node's consent page is the node's wallet.
`/pay/:obligation?payer=core` pays from the Kidgarten core node instead (see
`evidence/s4-2-runs.md` for why that was needed in the run).

## Running against the demo network

The demo network is `kidgarten-demo` (see `notes/running-the-dev-network.md`). With it running at
a port offset and no proxy, from this folder (certificate and key from `mkcert`, an Ed25519 key
file for the client; keep all three out of git):

```sh
ORCH_DEMO=1 ORCH_STATE=$STATE ORCH_OFFSET=24000 \
  ORCH_TODAY=2026-12-17 ORCH_RECORD=$LOGS/record.jsonl mix phx.server
```

`ORCH_FRONT_DOOR_PORT=34300` is optional: set it only when nothing serves the front door's names on
port 443. A periphery payer needs 443 served (`../dev-443-forwarder/`) and the dev-only patches in
`patches/`; the whole clean start is in `../../notes/running-the-dev-network.md`, "The demo network,
from clean". Reminders are recorded on the organiser screen and delivered to no one: this demo has no
message channel.

`ORCH_STATE` holds `client-ed25519.pem`, `cert.pem` and `key.pem`; `ORCH_PORT` (default 4443) is
the harness's HTTPS port; `ORCH_TODAY` sets the day reminders are judged on (a *design choice* for
runs, the trip being due 16 Dec). The seeded collections are `d1-direct`, `trip`,
`d10-fundraiser` and `d3-split` (one expense split between school and association, paid one leg at a
time from `/pay/:oid?leg=school` and `?leg=gift`); the wallet addresses of the fixtures are rewritten in memory to the run's ports.

### The optional chain collections

With `ORCH_DEMO=1` the harness seeds the four collections of the ten-minute script. Two more are
optional and off by default:

- `ORCH_CHAIN=1` adds `chain-trip` (S3a: the teacher's wallet collects) and `chain-deposit` (S3b: the
  same wallet pays the school's collection).
- `ORCH_COLLECTIONS=a,b` replaces the list with exactly those fixture collection ids.
- `ORCH_FIXTURES=<dir>` reads fixtures from another directory.

One wallet collects on one collection at a time (shared-wallet rule), so S3a and S3b never run
together with the default trip. The amount of S3b is typed in its fixture; the app does not link it
to what S3a collected.

### The network view

With `ORCH_DEMO=1` the harness also records a run for the network view and serves it at
`https://localhost:<ORCH_PORT>/view` (a page embedding [`../../network-view/`](../../network-view/)
that catches up from `GET /view/log.jsonl` and then follows live). Settings, all optional:

- `ORCH_NV_RUN`: the run's label (default a generic one).
- `ORCH_NV_LOG`: the JSON-lines run log to write; recorded runs replay from it.
- `ORCH_NV_FEED`: comma-separated JSON-lines files the harness tails for what it does not see itself
  (packets, hub events, ledger transactions), written by
  [`../network-view-feed/feed.ts`](../network-view-feed/README.md).

Reload the page after the harness restarts: a new run numbers its events from 1, and a page left
open from the run before shows none of them.

The recorder (`Orchestrator.NetworkView`) adds the adapter's quotes, consent and payment statuses,
the incoming payments the harness read, and the collection totals, each with its own time, and gives
every line a `seq` in arrival order. It does nothing without a run being started.

## The fixtures

`Orchestrator.Fixtures` reads `fixtures/*.json` as they are. `test/orchestrator/fixtures_test.exs`
seeds all 87 obligations, checks that the schedule rule rebuilds every fixture schedule, replays
the trip, the split and the fundraiser through the mock to their expected totals, replays all
eight scripted failure cases step by step, and replays the winter-camp reads of `schedules.json`
(two fixtures corrected by the domain gate: Q1 and Q10 in `../OPEN_QUESTIONS.md`).
