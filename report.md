# Dassie Flow: the report

Dassie Flow asked one question: **can an application provider, called Kidgarten here, run a Dassie
node and integrate community payments across nodes that other people control, without taking
custody of its users' funds?** It answered it on a local Dassie network with test assets and
synthetic participants, between 7 and 14 December 2026, as an entry in the Interledger hackathon.

Date of this report: 14 December 2026 · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` (the
pin in [`README.md`](README.md)) with the three patches in [`patches/`](patches/) · everything on
the local `kidgarten-demo` network ([`notes/demo-network.md`](notes/demo-network.md)), on Dassie's
fake XRP Ledger, with test XRP and a test dollar (DSUSD). No real money, no real person, no public
testnet run.

**Labels.** Every statement is *source* (Dassie's spec or code at the pin, by path), *inference*,
or *runtime observation* (a run, with its evidence file). Paths below are relative to this
repository unless they start with `spec/`, `crates/` or `apps/`, which are Dassie's. A
*decision* is a design choice of this project, open to challenge.

## The answer in short

- **As an integrator, yes** (*inference* from source, shown in runs): Kidgarten's app holds no
  node key and none of the users' funds. It holds grant tokens that can spend within limits each
  payer approved in their own wallet, while those grants stand ([`notes/keys-and-custody.md`](notes/keys-and-custody.md) §4–5;
  [`evidence/s4-3-d1.md`](evidence/s4-3-d1.md), [`evidence/s5-3-d7.md`](evidence/s5-3-d7.md)).
- **As a core node operator, yes, for its own funds only**, with a bounded credit to each peer
  (*source*, [`notes/settlement.md`](notes/settlement.md); measured in [`notes/node-economics.md`](notes/node-economics.md)).
- **As a front door operator, it holds no funds and no node key, but it is not harmless**:
  combined with the core node every parent's payment crosses, it is in a position to keep incoming
  payments for payers whose client checks no signature (*source*, Dassie's own design text; not run;
  [roles](#4-roles-custody-key-control-security-and-regulatory-questions)).
- **As a host of someone else's node, no**: that is full custody in practice, whoever holds the
  passphrase (*inference* from source; no hosted node was run).

## 1. What Dassie brings beyond Open Payments

Open Payments is the API every Dassie node serves. What a Dassie network adds is underneath it:
self-owned nodes that route, convert and settle with each other. Status after the final gate
([`evidence/s6-2-final-gate.md`](evidence/s6-2-final-gate.md), [`notes/capabilities.md`](notes/capabilities.md)):

| Capability | Status | Evidence | Not shown |
|---|---|---|---|
| Self-owned nodes | **shown in demo**: consent in the payer's own wallet, every answer signed by that node's key | [`evidence/s5-4-gate.md`](evidence/s5-4-gate.md), [`evidence/s5-3-d7.md`](evidence/s5-3-d7.md) | dev keys come from a public table; one node restored from its phrase once (below) |
| Peer-to-peer network | **shown in demo**: bilateral peerings and books | [`evidence/s5-2-d6.md`](evidence/s5-2-d6.md), `s5-4-gate.md` | discovery beyond one bootstrap node |
| Core and periphery roles | **shown in demo**: parents' periphery nodes pay through an uplink and forward nothing | `s5-4-gate.md`, [`evidence/s3-2-gate.md`](evidence/s3-2-gate.md) | promotion to core (dev networks name core nodes) |
| Multi-hop routing | **shown in demo**: payer → Kidgarten node → payee; fee weighting **source only** | [`evidence/s5-1-d5.md`](evidence/s5-1-d5.md), `s5-4-gate.md` | one path per destination, so no choice to weigh |
| Fees and spread | **shown in demo**: a 1 % fee booked 0.010101010 USD on `revenue/fees` | `s5-1-d5.md`, `s5-4-gate.md` | the spread is never booked apart from the curve |
| Cross-currency payments | **shown in demo, with a per-payment limit**: one payment stops at about 49 USD (50 and 75 USD fail); payments below it pass, several in a row too | [`evidence/s5-1-d4-balanced.md`](evidence/s5-1-d4-balanced.md), `s5-4-gate.md`, [`evidence/s18dec-cross-asset-size.md`](evidence/s18dec-cross-asset-size.md) | the limit is set by the converter's inventory, not by Open Payments |
| Settlement hubs | **shown in demo** on the fake XRP Ledger: settlement requests, hub operations, deposits, withdrawals, one ledger transaction per move | `s5-2-d6.md`, `s5-4-gate.md` | the escrow's guarantees and a stopped validator: source only |
| Liquidity and market making | **seen running** for a node refilling its hub and for a drained node | `s5-1-d4-balanced.md`, [`evidence/s5-1-f5.md`](evidence/s5-1-f5.md) | no swap and no market maker ran |
| Front doors and names | **shown in demo** for node-ID addresses and signatures | `s5-3-d7.md`, `s5-4-gate.md` | names (`<name>.<domain>`); the Elixir SDK, the one client run, checks no signature (*inference:* neither does any plain Open Payments client) |
| Open Payments | **shown in demo** | `evidence/s4-3-*.md`, `evidence/s5-2-*.md`, [`evidence/s2-3-sdk-on-dassie.md`](evidence/s2-3-sdk-on-dassie.md) | a grant made before a partial payment cannot pay the remainder |
| Packetised payments (STREAM) | **shown in demo** for the largest packet: 506 packets for 25 USD; the in-flight cap seen in part | [`evidence/s5-4-logs/A/d4-25.txt`](evidence/s5-4-logs/A/d4-25.txt), `notes/node-economics.md` | the cap's exact size |

## 2. What worked

The demo scenarios (D) and failure cases (F), as the final gate left them
([`evidence/s6-2-final-gate.md`](evidence/s6-2-final-gate.md) §3–4; [`notes/capabilities.md`](notes/capabilities.md)).
All *runtime observation*.

| ID | What | Verdict | Ran | Evidence |
|---|---|---|---|---|
| D1 | Direct payment | passed: 10.00 XRP from a parent's periphery node to the association, consent in the parent's wallet | once | [`evidence/s4-3-d1.md`](evidence/s4-3-d1.md) |
| D2 | Group collection (school trip) | passed: 45.00 USD, 1 of 20 families; reminders recorded, not delivered. A second family's 25.00 USD recorded for the network view; three families paid 95.00 USD in the D8 run | once, plus one payment | [`evidence/s4-3-d2.md`](evidence/s4-3-d2.md), [`evidence/s5-6-runs.md`](evidence/s5-6-runs.md), [`evidence/s6-1-d8.md`](evidence/s6-1-d8.md) |
| D3 | Split payment, one leg failed | passed: gift leg expired on purpose, school leg stood, replacement paid, 30.00 of 30.00 | first run, then twice from clean | [`evidence/s5-2-d3.md`](evidence/s5-2-d3.md), `s5-4-gate.md` |
| D4 | Cross-asset contribution | passed at 25 USD (XRP → the school's DSUSD); **a single payment stops at about 49 USD**; 40, 25, 25 and 40 in a row passed (18 Dec) | first runs, then twice from clean; the limit on four more networks | `s5-1-d4-balanced.md`, `s5-4-gate.md`, `s18dec-cross-asset-size.md` |
| D5 | Routing and fees | passed: 1 % fee, 0.010101010 USD booked, route d8 → d5 → d6 | first run, then twice from clean | `s5-1-d5.md`, `s5-4-gate.md` |
| D6 | Settlement over hubs | passed on the fake ledger | first run, then twice from clean, once more with the ledger side | `s5-2-d6.md`, `s5-4-gate.md` |
| D7 | Parents' addresses under the front door | passed: five addresses resolved, every answer verified against the node's key, four forgeries refused by the verifier (the Elixir SDK, the only client run, accepts them) | first run, then twice from clean | `s5-3-d7.md`, `s5-4-gate.md` |
| D8 | Independence (app replaced, domain moved) | ran: money stayed where it landed and a fresh app found it, **but as unmatched receipts matched by hand from a shell**; after the domain change only new addresses resolved | once | `s6-1-d8.md` |
| D9 | The Kidgarten node down | ran: with one uplink every payment is lost while it is down; *inference:* a second uplink saves only payments that do not need that node | once per configuration | [`evidence/s6-1-d9-f2.md`](evidence/s6-1-d9-f2.md) |
| D10 | Fundraiser with a target | passed: 20.00 of 1,000.00 XRP; progress, not escrow | once | [`evidence/s4-3-d10.md`](evidence/s4-3-d10.md) |
| F1 | Consent never given in time | as expected: expired on the node's signal, a late approval paid nothing, new request issued | once | [`evidence/s4-3-f1-f4.md`](evidence/s4-3-f1-f4.md) |
| F2 | A node or route down while paying | as expected: refused at the quote before money moved; the payment in flight resumed and stopped at its amount | once per configuration | `s6-1-d9-f2.md` |
| F3 | Partial payment | as expected: 4 credited once, 6 left due, remainder completed at 10.00 | once | [`evidence/s5-2-f3.md`](evidence/s5-2-f3.md) |
| F4 | Duplicate notifications, reconcile twice | as expected: totals unchanged | once | `s4-3-f1-f4.md` |
| F5 | A drained converter | as expected in outcome, poor for the payer: quoted at 5.03 × spot, failed at the deadline after ten minutes, nothing debited | once | `s5-1-f5.md` |
| F6 | Recovery | restart on own data: everything watched resumed, routes and uplinks back in 16–72 s after 4.5 minutes down, the stuck payment complete at +109 s. Restore from the phrase: see [below](#restoring-a-node-from-its-phrase) | restart three times; restore once, one node | [`evidence/s6-1-f6.md`](evidence/s6-1-f6.md) |

Also built and checked: the orchestrator's money rules with a property test and a planted fault
for each rule ([`notes/money-rules.md`](notes/money-rules.md), `harness/orchestrator/`; `mix test`
159 passed at the final gate), the adapter contract with a JSON Schema and 40 validating examples
([`notes/adapter-contract.md`](notes/adapter-contract.md)), synthetic fixtures with a validator
([`fixtures/`](fixtures/): "all fixtures valid (8 files, 87 obligations, 7 wallets)" at the final
gate), and the network view with its recorder and feed ([`network-view/`](network-view/),
[`evidence/s5-6-runs.md`](evidence/s5-6-runs.md)).

## 3. What did not work, or was not shown

- **A single cross-asset payment stops at about 49 USD** on the demo network. A 50 USD payment
  delivered 48.31 and 49.40 USD, then the payer's node ended it at its 10-minute deadline, as the
  later packets' rate fell short of the quote (*runtime observation*, [`evidence/s5-4-gate.md`](evidence/s5-4-gate.md)).
  Tested again on 18 Dec 2026 on four fresh networks, with the association's node d7 paying
  through d5, as port 443 was taken and a parent's node could not quote
  ([`evidence/s18dec-cross-asset-size.md`](evidence/s18dec-cross-asset-size.md)). 50 and 75 USD
  both stopped at 99.3 XRP sent and 49.398 USD delivered. With d5's rebalancing factor `k` set to
  0, 50, 75 and 100 USD completed at spot. With `k` at its default 5 %, 40, 25, 25 and 40 USD
  completed in a row, each a little dearer (*runtime observation*). *Inference:* each payment moves
  d5's pricing curve, and the quote, linear in the amount with 1 % of room, does not price that.
  At `k` = 5 % the room is used up after about 5 % of the converter's value, about $49 for d5's
  $1,000. **The limit is per payment and scales with Kidgarten's inventory**; the demo pays 25 USD.
- **A parent on a periphery node could not pay as an Open Payments client at the pin**: it signs
  under `<node ID>.dassiepay.net`, so the receiver looks for its keys on the public internet and
  answers 401 (*runtime observation*, [`evidence/s4-2b-periphery-names.md`](evidence/s4-2b-periphery-names.md)).
  The demo runs with a dev-only patch ([`patches/periphery-main-name.patch`](patches/periphery-main-name.patch))
  and a loopback port-443 forwarder ([`harness/dev-443-forwarder/`](harness/dev-443-forwarder/)).
  Filed upstream as [justmoon/dassie#872](https://github.com/justmoon/dassie/issues/872), a design question for Dassie's maintainers.
- **The front door's consent page never moved on in Safari** at the pin, because of its content
  security policy (*runtime observation*, `s4-2b-periphery-names.md`). Fixed in a patch, filed
  upstream as [justmoon/dassie#870](https://github.com/justmoon/dassie/issues/870), with the fix as pull request [justmoon/dassie#871](https://github.com/justmoon/dassie/pull/871) ([`notes/dassie-issue-drafts.md`](notes/dassie-issue-drafts.md)).
- **A grant approved for the whole amount cannot pay the remainder after a partial payment**: the
  quote is refused, "the receiver does not accept that much" (*runtime observation*, `s5-2-f3.md`).
  The harness asks the wallet again for the rest; whether to quote the remainder instead is open
  (`harness/OPEN_QUESTIONS.md`, Q13).
- **Replacing the app loses the link from money to families.** A fresh app found every receipt but
  not whose it was; the match was made by hand from a shell (*runtime observation*, `s6-1-d8.md`).
- **The Kidgarten node is a single point of failure** in the demo topology: every parent's only
  uplink and the only converter (*inference* from `s6-1-d9-f2.md`; [`notes/operations.md`](notes/operations.md)).
- **No swap between peers and no market maker ran;** the escrow's guarantees, promotion to core,
  names under a front door and fee weighting of a route are source only.
- **Most scenarios ran once.** Only D3–D7 were repeated from clean networks.

### Restoring a node from its phrase

As the final gate left it (*runtime observation*, one node, d10, once, [`evidence/s6-1-f6.md`](evidence/s6-1-f6.md)):
restored from its 20-word phrase alone, the node read **its identity and its balances again**: the
same node ID, its XRP Ledger account at 851.137642 XRP and its hub account at 95.936658 XRP, as
before. Its grants, payments and holds were gone. It made **no payment in 13 minutes through its
former uplink**: the uplink re-sent a settlement of sequence 4 and the restored node refused it
**90 times**; the peering ended for want of room, twice.

Checked again on 15 Dec 2026 at the unpatched pin ([`evidence/s15dec-issue4-proof.md`](evidence/s15dec-issue4-proof.md)): the refusal is *source* (`crates/dassie-peer/src/node/settle.rs:481-488`, anything but the next sequence gets 400) and was reproduced (*runtime observation*) on Dassie's own `two-hubs` scenario, where it hits **every** former peer. What is **not shown** is that the refused settlement is why the room is short: over a hub that message books nothing (*source*), and which of the two keeps the room short is untested. "Cannot pay at all" is **refuted**: a hub withdrawal from the restored node worked at once (5 XRP to its ledger account); it cannot pay over Interledger through its former peers. A restore from a copy of the data made when the node stopped brought everything back within a minute (*runtime observation*); a peer it never settled with was tried by test only.

## 4. Roles: custody, key control, security and regulatory questions

From source, as corrected at the final gate ([`notes/keys-and-custody.md`](notes/keys-and-custody.md) §5,
[`notes/keys-inventory.md`](notes/keys-inventory.md), `evidence/s6-2-final-gate.md` §2–3). Every
custody line is *inference* from the sources cited there; no node was hosted for anyone.

| Role | Custody and key control | Exposure | In this project |
|---|---|---|---|
| Integrator | none of the users' funds; its own client key, and grant tokens that spend within owner-approved limits while they stand | misuse or loss of those tokens, within the limits | built and run |
| Core node operator | own funds only; the node key in its database is the full spending key for them | its hold toward each peer plus at most 2.5 largest packets in flight per method each way | run (d5) |
| Front door operator | **no funds and no node key; cannot sign for a node. But it reads the STREAM secret of every incoming payment it passes on, and an operator that also runs a node on the payment's path could keep such a payment when the payer's client does not check the node's signature.** The demo's Kidgarten is in that position: it runs the front door and d5 | availability; the addresses under its domain; the above | run; the keeping **not run** |
| Managed host for organisation nodes | **full custody in practice, whoever holds the passphrase**: the database holds the node key; the socket is owner access; no rotation or revocation; the host can obtain the phrase through the wallet page it serves. No arrangement avoiding it was found | high | analysed, not built, not run |
| Hub sponsor | own funds; holds the escrow master key, which is disabled at the end of setup, and validators take an escrow only with it disabled | the escrow's reserve and fees (2 XRP by default), not the members' money | dev scenario only |
| Hub validator | one escrow signing share of 3f+1, never alone | consensus and liveness duties | dev scenario only |
| Market maker | own funds; its host keeps the passphrase file, so strictly more than a node host | market risk (*inference*) | **not run** |

**The front door caveat in full** (*source*): a front door terminates TLS, so it "reads the requests
and answers, including the STREAM secret of an incoming payment" (`spec/areas/http.md`, front doors,
"What it sees"), and "a front door whose operator also sits on the payment's path could fulfill the
payment's packets itself and keep them" for a client that does not check the node's signature
(`spec/designs/periphery.md`, "What clients that do not check trust"). *Runtime observation:* the
Open Payments client this project uses accepted all four forged answers a stand-in dishonest door
produced, while the project's own verifier refused each ([`evidence/s5-3-d7.md`](evidence/s5-3-d7.md),
[`harness/s5-3-front-door/verify.ts`](harness/s5-3-front-door/verify.ts)). So a Kidgarten that runs
both should make its own app verify node signatures, and say plainly to parents what it could see.

**One node, many wallets?** No (*source*): a node is one owner's one wallet; independent wallets are
separate nodes, which D7 shows behind a front door ([`notes/keys-and-custody.md`](notes/keys-and-custody.md) §4).

**Security and regulatory questions:** seventeen, each with the fact it rests on, none answered as
law ([`notes/custody-questions.md`](notes/custody-questions.md)). The ones that decide the business
case: Q1–Q4 (whether hosting a node is custody, and whether any arrangement avoids it), Q11 (whether
forwarding with fees is a regulated activity), Q12 (the front door position above), Q16 (no key
rotation or revocation), Q17 (everything here is the test realm).

## 5. Node economics, as measured

*Test money only; nothing here is a price, an income or a cost in real money, and nothing says that
running a node pays.* From [`notes/node-economics.md`](notes/node-economics.md) and the phase 5 gate.
All against Dassie's dev spot rate of 2 XRP per USD (*source:* `apps/dev/src/rates.ts`).

| What | Figure | Label, evidence |
|---|---|---|
| **Cost of a cross-asset payment, balanced converter, default charges** | **+0.26 % over spot**: 50.130 XRP for 25 USD | runtime observation, `s5-4-gate.md` (networks A and B), `s5-1-d4-balanced.md` |
| Same, with a 1 % fee and 0.5 % spread set on d5 | +1.78 % (50.892 XRP); includes the fee and the spread | runtime observation, `s5-1-d4-balanced.md` |
| **Same, from the unbalanced start** (d5 holding about five times more XRP than DSUSD in value) | **about 11–12 % over spot**, fee and spread 0 | runtime observation, [`evidence/s2-2-two-hubs.md`](evidence/s2-2-two-hubs.md), `s3-2-gate.md`, [`evidence/s5-1-d4.md`](evidence/s5-1-d4.md) |
| After the converter was drained (F5) | quoted at 5.03 × spot; failed | runtime observation, `s5-1-f5.md` |
| Largest single cross-asset payment at the demo's inventory | **about 49 USD**: 50 and 75 USD stop there, 40 passes; payments in a row pass, each a little dearer (2.008 to 2.047 XRP a dollar over four) | runtime observation and inference, `s5-4-gate.md`, `s18dec-cross-asset-size.md` |
| A 1 % forwarding fee | 0.010101010 USD booked on 1.0101 USD forwarded | runtime observation, `s5-1-d5.md` |
| Hub operation and XRP Ledger fees | 0.00001 of the asset per operation; 10 drops per ledger transaction; four orders of magnitude below the curve's effect | source and runtime observation, `notes/node-economics.md` |
| Capital in each hub | about 1,000 largest packets (100 XRP or $100), floor 900, ceiling 1,100 | runtime observation, `notes/node-economics.md` |
| Exposure to each peer | under about 11 largest packets per peering per method (about $1.10), growing with peerings, not volume | inference from runtime observation, same |
| Capital for the demo's Kidgarten node with two hubs | at least 110 XRP and $110, plus balanced inventory of each asset sized to the largest payment it should carry | inference, same |

*Inference:* the first limit a converting node hits is its **price, not its balance**: its inventory
curve moves faster than the 1 % margin a payer's quote allows. A balanced converter earns what its
owner sets, and the curve then costs the payer little. An unbalanced one earns from the curve and
drains itself doing so. With one path per destination, a fee raises what payers pay and attracts
no traffic; fees shape routes only where two nodes can forward the same traffic.

## 6. Operations

What an operator sees and does, from the phase 6 runs ([`notes/operations.md`](notes/operations.md)):
a core node that dies comes back by itself on its own data (*runtime observation*, `s6-1-f6.md`);
there is no alert of any kind in the dev environment, and nothing tells a payer's app that an
uplink is down except a failing quote (*runtime observation*, `s6-1-d9-f2.md`); an app that restarts
needs its receipts matched again by hand (`s6-1-d8.md`); a front door whose domain changes breaks
every stored URL while everything on the nodes survives (`s6-1-d8.md`).

## 7. What the network performs, and what the app simulates

| Feature | The app (simulated) | The Dassie network (performed) | Evidence |
|---|---|---|---|
| Collections, obligations, due dates, targets, pledges, totals, the one-attempt rule | **yes**, from fixtures and the receipts the network reports | — | [`evidence/s4-3-gate.md`](evidence/s4-3-gate.md), `notes/money-rules.md` |
| Reminders | **recorded only, never delivered**: the demo has no message channel | — | `s4-3-d2.md` |
| Consent | asks for it and returns | **yes**: the payer approves in their own node's wallet | `s4-3-d1.md`, `s5-3-d7.md` |
| Sending the payment (STREAM, ILP) | — | **yes**: payer node → Kidgarten node → collector node | `s5-4-gate.md`, `s5-1-d5.md` |
| Conversion between assets | — | **yes**, at the Kidgarten node, at most 25 USD per payment | `s5-1-d4-balanced.md`, `s5-4-gate.md` |
| Settlement between peers, hubs, the ledger | — | **yes**, on the fake XRP Ledger | `s5-2-d6.md`, `s5-4-gate.md` |
| Matching money to a family after the app was replaced | **by hand, from a shell** | the money stays in the collector's incoming payments | `s6-1-d8.md` |
| The network view | draws only recorded events; its captions are the author's and say so | the hops, hub events and ledger transactions come from the nodes' own streams | `s5-6-runs.md`, [`evidence/s6-2b-check.md`](evidence/s6-2b-check.md) |

## 8. Usefulness: who would want this, and for what

*Inference*, from what exists here; no real user tried any of it.

- **A team designing a payments module for a community app** (in this project, OCC): the adapter
  contract and its schema, the money rules with their property tests, and
  [`occ-handoff.md`](occ-handoff.md), which says what a payment-provider interface needs when the
  provider is a network of self-owned nodes.
- **Dassie's maintainers:** four upstream issues with evidence (three filed, two of them with their fix as a pull request,
  and one more drafted here), the first runs of a front door with periphery payers paying over Open
  Payments, and a demo scenario patch.
- **Anyone integrating with Dassie in another language:** the signature verifier
  ([`harness/s5-3-front-door/verify.ts`](harness/s5-3-front-door/verify.ts), Node's crypto only),
  the adapter contract (JSON Schema), the fixtures, and the network view (no build step, no
  dependencies).
- **The community scenarios** (D1 direct, D2 collection, D3 split, D10 fundraiser) are the ones a
  school, a parents' association or a club would recognise; the demo shows that each can run with
  every participant on their own node. Whether such users would accept running or renting a node is
  not something this project can answer.

## 9. Acceptance criteria

The final gate marked 14 met, 2 partly met, 1 not met (`evidence/s6-2-final-gate.md` §4). The one
not met was the integration handoff; [`occ-handoff.md`](occ-handoff.md) is written by this session,
so it is now **met as a document** (the owner carries it over). That makes **15 met, 2 partly met**:

- **Reproducible traces and flows: partly met.** D3–D7 were reproduced from clean networks; the
  rest ran once ([`notes/capabilities.md`](notes/capabilities.md), "How often each scenario ran").
  The startup instructions were followed by later sessions, never by an outsider.
- **Evidence for liquidity: partly met.** A node refilling its hub and a drained node were seen;
  swaps between peers and a market maker never ran.
- **Says which features are simulated:** met in the written record (section 7); the demo script
  says it on stage ([`demo-script.md`](demo-script.md)).

## 10. How AI was used

Every line of code and every note here was written by Claude Code sessions on the organisation's
Claude account; a person, the project's owner, set the questions, chose the models, answered the
decisions put to them, and ran the demo screens. Each session ended with an *As built* record whose
last three lines are its AI use ([`as-built/`](as-built/)). This section sums them.

### The workflow

- **One session, one task, one record.** 29 recorded sessions (28 *As built* records and one
  debugging session that left none), plus this one. A session read only its task, the Dassie spec
  areas it named and the previous session's record.
- **The model by where a mistake would be silent** (*decision*): Opus for judgment and every gate,
  Sonnet for execution against a complete spec, and Fable, kept short, where a wrong answer would
  pass every test: the custody judgment (S1.3b), the money rules before any code (S4.1a), and the
  final check of the custody and money claims (S6.2c). Fable ran only on usage credits, so each
  Fable step was cut down to one judgment over a prepared input.
- **Gates.** After each phase an Opus or Fable gate ran Claude Code's `/code-review` on the diff,
  then its own adversarial review of the claims, and committed. Sonnet sessions never committed.
- **Three labels and evidence files** kept every claim checkable by the next session.

### At each stage, what AI got wrong and who caught it

| Stage | Sessions | What AI got wrong | Caught by |
|---|---|---|---|
| Learning the spec | S1.1–S1.3b | heading citations and schema line numbers; the reading itself corrected five of the project's working assumptions (names roadmap-only, conversion at spot with fee 0, the sponsor signing the genesis certificate, among others) | the sessions themselves; **the owner** caught that S1.3b started on the wrong model |
| Dassie's own scenarios | S2.1–S2.3 | port offsets that collided; a periphery wallet failure first taken for a scenario fault; an SDK grant shaped as the README example, which Dassie refuses; a draft attributing statements to a non-public talk | the sessions; the S2.3 gate reworded the talk attribution |
| The demo network | S3.1–S3.2 | the front door asked on its own port (421); hop order by arrival time | the sessions |
| The orchestrator | B6, S4.1a–S4.3, S4.2b | a filter that dropped unmatched receipts; tests expecting payer events to move attempts; date sorting; a "pays twice" re-entry and a verification bypass first stated more strongly than the source supports; a network start that silently ran the wrong scenario; one use of `git stash` against the working rules | the gates (S4.1d, S4.3); **the owner** answered seven domain questions and decided two contract gaps (G1, G2) |
| Network scenarios | S5.1–S5.6 | a route script that read only the oldest 1,000 packets; a few figures misread in drafts; a feed that took a peering number for a node ID; buffered writes the page could not read; an obligation ID guessed | the sessions and the S5.4 gate; **the owner** asked for d5's inventory to be balanced and D4 rerun at 25 USD, which replaced the 11–12 % cost with +0.26 % |
| Independence and the final gate | S6.1–S6.2c, CR1 | a port offset over the dev server's limit; a by-hand match that crashed the store; a feed hop-naming join that could name the wrong node (CR1); claims about the front door ("cannot move anyone's funds"), the restore ("continue elsewhere") and the conversion cost (11–12 %) stated more strongly than the runs or the source support | the S6.2b gate found CR1; the S6.2c gate corrected the three claims |

*Runtime observation* from the records: the gates caught more than the sessions did, and every
correction of a claim's strength came from a gate or from the owner, never from the session that
made it. Two things went wrong outside the code: several sessions started on a different model
from the one chosen and were switched by the owner (S1.3b, S4.1b, S4.1c, S5.1, S5.3, S6.1); and a
debugging session that another session started on its own filed upstream issue 1 and its pull
request before the project had decided to file anything ([`as-built/s4-2b.md`](as-built/s4-2b.md)).
Since then the owner files every upstream issue.

### Spend

**No session total exists.** Claude Code reports no per-session token count or cost, and an idle
session cannot be read. What the records hold, restated as figures (*runtime observation* of the
app's usage card, as each record or the owner noted it):

| What | Figure |
|---|---|
| Sessions with a context size at their end | 16 of 29: S1.1 288k, S1.2 190k, S1.3a 213k, S1.3b 175k, S2.1 88k (after a compaction), S2.3 314k, S3.1 223k, S4.1a 55k, S4.1b 196k, S4.1c 334k, S4.1d 317k, S4.1d answers 200k, S4.3 545k, S5.1 584k, S5.3 258k, S6.1 395k tokens. A context size is what was in the window, not what was billed; they are not summed |
| Sessions with no figure at all | 13: B6, CR1, S2.2, S3.2, S4.2, S4.2b, the debugging session, S5.2, S5.4, S5.6, S6.2a, S6.2b, S6.2c |
| Usage credits spent on the account, December | US$2.92 (8 Dec, after four sessions) → 6.85 → 8.31 (8–12 Dec) → 13.44 (12 Dec) → 17.69 (13 Dec, unchanged at the end of S6.1 on 14 Dec) → **26.67** (14 Dec, during S7.1, after the S6.2c Fable gate), of a 100.00 monthly allowance. Fable sessions draw on credits; account-wide, not this project's alone |
| The account's weekly plan limit | 5 % (8 Dec) → 26 % → 44 % (12 Dec) → 69 % (13 Dec) → 76 % → 81 % → **86 % (14 Dec, during S7.1)**. The 5-hour window was used up once (12 Dec, S4.3) and reached 98 % once (S4.1d) |
| The seat | a Team standard seat; its subscription is not apportioned here |

So the honest total is: **US$26.67 of usage credits by 14 December, and 86 % of one seat's weekly
limit over the project's week of 8–14 December**, both account-wide; per-session spend was **not
measured** for any session. S7.1's own figure is in [`as-built/s7-1.md`](as-built/s7-1.md).

## 11. How the sessions mirrored Dassie's own workflow

Dassie's repository asks its contributors, people or agents, to read the spec for what they touch,
keep the spec as the source of truth and cite it by path and heading, have pull requests reviewed
by an AI reviewer, and test the network in a deterministic simulation (*source:* `AGENTS.md`;
`spec/README.md`). This project did the same where it could:

- **The spec as source of truth:** every note cites Dassie's spec or code by path at the pin, and
  every claim carries a label ([`notes/`](notes/)).
- **An AI reviewer:** every gate ran `/code-review` before its own review, and recorded each finding
  and what became of it (for example [`evidence/s6-2-final-gate.md`](evidence/s6-2-final-gate.md) §1).
- **Simulation:** five simulation seeds and two seed ranges passed at the pin before the failure
  runs ([`evidence/s6-1-sim-seeds.md`](evidence/s6-1-sim-seeds.md)).
- **Changes to Dassie** stayed on local branches and are exported as patches with the commit they
  apply to ([`patches/`](patches/)); upstream issues follow Dassie's shape
  ([`notes/dassie-issue-drafts.md`](notes/dassie-issue-drafts.md)).

## 12. Work that came before the hackathon

- **The project plan**, written before 7 December with Claude Opus. It is private and is not in
  this repository; nothing here quotes it.
- **The Open Payments Elixir SDK** (`open_payments_elixir` on Hex), the project owner's earlier
  work. The harness uses it as a library (1.0.1). Against 1.0.0, the S2.3 gate recorded four
  interop findings; two (a wallet address with a port, the interaction hash's encoding) no longer
  block in 1.0.1, and two remain as constraints the adapter works within (a debit limit alone)
  ([`evidence/s2-3-sdk-on-dassie.md`](evidence/s2-3-sdk-on-dassie.md), [`evidence/s4-2-runs.md`](evidence/s4-2-runs.md)).

Everything in this repository was written in the hackathon: its first commit is of 8 December
(`git log`).

## 13. Issues for Dassie

In [`notes/dassie-issue-drafts.md`](notes/dassie-issue-drafts.md): issue 1 (the consent page in
Safari) is filed as [justmoon/dassie#870](https://github.com/justmoon/dassie/issues/870) with its fix,
[#871](https://github.com/justmoon/dassie/pull/871); issue 2 (a node behind another front door cannot pay
as a client) as [#872](https://github.com/justmoon/dassie/issues/872); issue 3 (a 401 that hides the
other wallet's reason) as [#873](https://github.com/justmoon/dassie/issues/873) with its fix,
[#874](https://github.com/justmoon/dassie/pull/874). Issues 2 and 3 were filed on 15 Dec 2026 with the owner's approval. Issue 4 (a node
restored from its phrase cannot settle with a former peer) is drafted by this session and checked in
[`evidence/s15dec-issue4-proof.md`](evidence/s15dec-issue4-proof.md) (upstream `main` still the pin, no duplicate; the cause in the draft is not shown); it is not filed, and the corrected text in that file is what to file after the demo. The feed's hop-naming problem (CR1) was this project's own, fixed
in [`harness/network-view-feed/`](harness/network-view-feed/) ([`evidence/s6-cr1-hop-naming.md`](evidence/s6-cr1-hop-naming.md)).

## 14. Not run, not met, not checked

- Nothing ran on the public testnet; everything is the fake XRP Ledger.
- No hosted node, no swap, no market maker, no promotion to core, no names under a front door, no
  route with a choice for fees to weigh.
- The front door keeping a payment: Dassie's design text only.
- A restored core node; a peer a restored node never settled with, on a network (test only); what keeps a restored node's room short.
- Not checked in a browser: two fixes to the live view page's catch-up. Not run against a network:
  the tidied recovery scripts ([`harness/s6-1-recovery/`](harness/s6-1-recovery/)).
- The demo script ran end to end twice from clean on 14 December, on the iOS Simulator with Safari,
  without help and without a change (*runtime observation*, [`evidence/s7-2-run-through.md`](evidence/s7-2-run-through.md));
  the network view ran there in the desktop app's browser pane, not yet in a desktop browser window.
