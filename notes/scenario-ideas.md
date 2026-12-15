# Scenario ideas: collections and chains that mirror real life

Written 15 December 2026, three days before the demo, as a brainstorm. **Nothing here has run**
except the periphery-receiver probe, added the same day (it passed; see "The topology and what has
actually been exercised"). Every scenario below is a proposal, and statements about d8 and d9 as
receivers marked *untested* predate the probe; the status of each part is labelled. Dassie revision
`610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` with the three patches in `../patches/`; the local
`kidgarten-demo` network and test assets only. All people and organisations are invented.

**Labels, as in `../CLAUDE.md`.** *Source* = a file in this repository or in Dassie, by path.
*Inference* = reasoned from sources, not run. *Runtime observation* = a recorded run, with its
evidence file. *Untested* = an inference waiting for a run. **Hours** are inference (an estimate of
one person's work including a rehearsal), never a measurement. **Money rules are not decided
here:** every place a rule would have to change is a question for the owner (end of this note).

## What the harness and the rules already give, in one paragraph

*Source* (`money-rules.md`, `../harness/orchestrator/lib/orchestrator/demo.ex`,
`../fixtures/`): a **collection** has one collector (school, teacher or parent, each a role with a
wallet of its own), one asset, and obligations with lines, schedules, waivers, a fundraiser
**target** (progress, never escrow) and **splits** (independent legs of one asset). A payment is
one incoming payment at the collector's wallet; the payer approves **in their own wallet**; only
the collector's node's report credits an obligation. The demo seeds four collections from fixtures
(`d1-direct`, `trip`, `d10-fundraiser`, `d3-split`); a new collection is a fixture file plus its id
in `@collections` (`demo.ex`) (*inference* from reading the code; nobody has added one since the
phase 4 gate). The payer of an obligation is "the live wallet the fixture names for it" (`demo.ex`
`payers/1`). **A "chain" therefore needs no new engine: it is a second collection whose one
obligation has the intermediary's wallet as payer** (*inference*). What the app does not know is
that the two collections are linked (§ "Gaps all chains share").

## The topology and what has actually been exercised

*Source* (`demo-network.md`, `../fixtures/directory.json`): **d5** the Kidgarten node (core, XRP
and DSUSD, converts); **d6** the school (core, DSUSD, USD at scale 9); **d7** the association (core,
XRP only); **d8, d9** parents paying DSUSD; **d10** a parent paying XRP; d1–d4 validators. The
parents are periphery nodes behind d5's front door. The fixtures already give the collector roles
a wallet each: the teacher is "a second role for Parent 2's node (d9)", USD, `/pay/dsusd`
(`c-teacher`); a collecting parent is d8, `/pay/xrp` (`c-parent`); the association is d7 (`c-assoc`).

| Part | Status | Evidence |
|---|---|---|
| A **core** node (d6 school, d7 association) as **collector** | **runtime observation** | D1, D2, D3, D10 (`s4-3-d1.md`, `s4-3-d2.md`, `s5-2-d3.md`, `s4-3-d10.md`) |
| A **periphery** node (d8, d9, d10) as **payer** through the harness, consent in its own wallet | **runtime observation**, needs the dev patch and the port-443 forwarder | D2 with d8, d9, D4 with d10 (`s7-2-run-through.md`, `s4-2b-periphery-names.md`) |
| Cross-asset payment, XRP payer to USD payee, **25 USD** | **runtime observation** (50 USD fails) | `s5-1-d4-balanced.md`, `s5-4-gate.md` |
| A **periphery** node as **collector** (an incoming payment created at d8, d9 or d10 by an outside Open Payments client through the front door, a payer's money arriving there) | **runtime observation, 15 Dec: pass.** d9 and d8 `/pay/dsusd` and d10 `/pay/xrp` resolved, accepted an incoming payment and received 1 USD (d10: 1.999950973 XRP), reported completed; also paid over Open Payments by d8's own node. The *orchestrator's* collector role at a periphery node (consent in a wallet, the report) was not run | `../evidence/s15dec-periphery-collector.md` |
| A **core** node other than d5 as **payer** through the harness | not run; `demo.ex` says a periphery wallet cannot pay without port 443 and offers d5 as a stand-in, so core payers were the planned easy case | *inference*, *untested* |
| A payment to d9 or d8's `/pay/dsusd` | **runtime observation, 15 Dec: pass** (d8 → d9, d9 → d8); the fixtures' two `untested` marks are now `runtime observation` | `../evidence/s15dec-periphery-collector.md` |
| d8's `/pay/xrp` while d8 runs only DSUSD schemes | answers 200 (*runtime observation*, `demo-network.md`); *inference* from the school's case: d8 would convert DSUSD→XRP on arrival, "about 2 % more" than a direct XRP address (`directory.json`, `w-school-xrp` note; `s5-4-gate.md` Q16) | *untested* for d8 |

Two things follow (*inference*). **First**, every scenario in which a teacher or a parent
*receives* money had one open technical question: does a periphery node work as an Open Payments
receiver in this network? **The 15 Dec probe answered it: yes** (*runtime observation*,
`../evidence/s15dec-periphery-collector.md`; recommendation step 1 below is done). What it did not
run is the harness in the collector role at a periphery node. **Second**, the association d7 and the school d6 were the only
receivers shown to work when this was written, so each scenario below has a *fallback* that moves
the receiving role to one of them; after the probe the fallbacks matter for the orchestrator's
role at a periphery node, and for S5, which needs d7 as a **payer** (*untested*).

## The scenarios

Amounts follow the demo's own limit: **no cross-asset payment above 25 USD** (`demo-script.md`,
"If something goes wrong"). Dates assume `ORCH_TODAY` as the demo sets it.

---

### S1. A birthday present kitty (a parent collects from other parents)

**Story.** Ana (invented) collects 10 USD from each of five parents for a class gift. Some pay
from their own phones in dollars, one holds XRP.

**Who is who.** Collector: **Parent 1, d8**, role `c-parent` (`directory.json`); payers d9 (USD,
DSUSD) and d10 (XRP); asset of the collection USD if d8's `/pay/dsusd` is used, XRP if its
`/pay/xrp` is used (the fixture chose XRP because that address was observed).

**Flow.** 1. Ana opens a `gift` collection, 10 USD per family, due date, no target. 2. Each parent's
screen shows 10.00 USD and a quote (d10: about 20.2 XRP). 3. Parent approves in their own wallet.
4. Packets d9 → d5 → d8 (d10 → d5 → d8 converting). 5. d8 reports the incoming payment; the app
credits the family. 6. Ana sees 3 of 5 paid; "Record reminders" for the rest (recorded, not delivered).

**Already handled.** The collector role "parent" with its own wallet (P9, P14; `money-rules.md`
§1, `collector-variants.json`, `trip-parent`); full-payment obligations, reminders, one attempt at
a time (§3, §4); everything on the paying side is D2/D4 (*runtime observation*). **Needs new
code:** none for the rules; a fixture file `fixtures/s1-birthday-gift.json` with five families,
`@collections` entry in `demo.ex` (*inference*). **Rule change:** none. **Not handled:** the
parents' obligation is the app's own record; Ana's node holds the money, nobody checks what she
does with it (that is the point of the next scenario).

**Nearest demo scenario.** D2 (group collection) with D4 for one payer.

**Effort.** 3–4 h if d8 receives (fixture, seed, one rehearsal); +1–2 h to find out first (probe).
**Fallback** (collector d7, association): 2 h, but then the "parent" is not a parent.

**Risks.** Technical: periphery receiver untested; d8's XRP address converting on arrival adds
about 2 % (*inference*). Custody questions: a person holding other people's money in their own node
is **not covered** by `custody-questions.md` (Q1–Q17 are about hosts, front doors, hubs and
sponsors); proposed as a new question below. Regulatory: Q17 (live realm) applies.

**What it adds for the judges.** That the *collector* can be an ordinary person with a node of
their own, not an institution: nobody in the middle, not even Kidgarten, holds the kitty. The
current demo only collects into the school.

---

### S2. The class supply fund (a teacher collects, with a target)

**Story.** Teacher Tomas (invented) asks each family for any amount toward a class supply fund,
target 200 USD; pledges come in at different sizes, two families pay half now and half later.

**Who is who.** Collector: **the teacher, d9**, role `c-teacher`, `/pay/dsusd`, USD. Payers: d8
(DSUSD), d10 (XRP, ≤ 25 USD). Because d9 is also the parent in the D2 demo, this scenario and
the trip step cannot both use d9's wallet tab at once (*source:* `demo-script.md` keeps d9's wallet
open as tab 2); S2 would use d8 and d10 as payers and keep d9 closed.

**Flow.** 1. Teacher opens a `fundraiser` collection, target 200 USD, open-ended pledges. 2. A family
pledges 40 USD in two instalments (20 now, 20 on a later date). 3. First instalment paid from d8;
the app applies it to the oldest scheduled amount. 4. d10 pays 25 USD, in XRP, converted at d5.
5. Progress shows 45 of 200 USD; passing 200 would change what is shown and nothing else.

**Already handled.** Fundraiser target as progress, not escrow, with a planted fault each (P12);
instalments, oldest-due-first (P18, `schedules.json`); partial payment and the remainder (P3, F3,
`s5-2-f3.md`, *runtime observation*); D10 ran with a 1,000 XRP target (`s4-3-d10.md`); an
unmatched receipt counted in progress (P19, *runtime observation* in D8 as matched by hand).
**Needs new code:** a fixture and a seed entry (as S1). **Rule change:** none.

**Nearest demo scenario.** D10 (fundraiser with a target), in USD instead of XRP, plus F3.

**Effort.** 4–5 h including the schedule fixture and a rehearsal with a deliberate partial payment;
needs the periphery-receiver probe (above). Fallback collector: d6 (school), 3 h.

**Risks.** Same periphery-receiver question. **Q8 of the rules applies** if the teacher also runs
S3 below: one wallet serving two collections holds unmatched money on the wallet until the organiser
assigns it (`money-rules.md` §4, owner decision 8 Dec); the demo should not put two collections on
d9 at once. A target that is not reached leaves "what the collector does" outside the rules (§5).

**What it adds.** A realistic *open-ended* contribution pattern (different sizes, instalments)
in front of the same engine; progress that does not pretend to be escrow, said plainly.

---

### S3. Parents → teacher → kindergarten (a chain, trip money forwarded)

**Story.** Parents pay Teacher Tomas 25 USD each for a trip; Tomas then pays the kindergarten
(the school, d6) the 100 USD trip deposit for four children. Tomas never hands money to an app; he
approves his own outgoing payment in his own wallet.

**Who is who.** Collection A: collector **d9** (teacher, USD); payers d8 (DSUSD) and d10 (XRP).
Collection B: collector **d6** (school/kindergarten, USD), one obligation "Trip deposit, class of
Tomas", payer **d9** (the teacher's wallet, live).

**Flow.** 1. Parents pay collection A (as S1/S2). 2. The app shows the teacher what has arrived
(100.00 USD). 3. The organiser opens collection B with one obligation of 100 USD whose payer is the
teacher's wallet. 4. Tomas's wallet shows "Up to $100 … They receive $100.00 … One payment request
at d6", he approves; packets d9 → d5 → d6 (DSUSD to DSUSD, same asset). 5. d6 reports 100 USD; the
school's collection shows it paid. 6. Two receipts, on two nodes, each credited only on the
receiving side's report.

**Already handled.** A periphery node paying a core collector with consent in its own wallet (D2,
*runtime observation*); a school collector with a fixed obligation (D2); **a single payment of
100 USD** in one asset. The money rules say nothing against one wallet being both a collector and
a payer (a receipt counts only on the collector wallet of its collection, P9), *inference*.
**Needs new code:** fixtures for two collections and the seed entry. **Not handled by the app
(rule gap):** nothing ties B's obligation to what A received; the organiser types 100.00 by hand,
and the app would not notice if A received 95. See the owner questions. **Rule change:** none
needed to run it; a "forwards" link would be one (Q-A).

**Nearest demo scenario.** D2 twice in a row, the second with a different payer and collector.

**Effort.** 6–8 h: fixture for both, seed, the probe into d9, one rehearsal of the whole chain,
the screen's wording ("what arrived" next to "what is owed forward"); **plus 1 h** if a 100 USD
single-asset payment turns out to need splitting into 25s (*untested*: only cross-asset payments
were limited to 25, `s5-4-gate.md`; a same-asset payment's size was not explored). Fallback:
replace the teacher by the association d7 (a core node, a proven collector and a likelier payer)
and call the role "parents' association treasurer", 4–5 h (S5).

**Risks.** Money rules: none broken (*inference*). Custody: Tomas holds the pooled money in a
node whose key he owns; proposed question N1 below. Technical: d9's balances (minted 100 DSUSD,
hub account about 100, `demo-network.md`) bound what d9 can forward; four 25 USD payments in, one
100 USD out is at the edge (*inference*), so the forwarded amount should be 75 or 50 in the demo.
Time: it touches the live demo's d9 tab; rehearse on a new state directory only.

**What it adds.** The thing real people do every week: pool, then pay on. It shows **each hop of a
chain keeps its consent and its custody** (parents approve their own; the teacher approves hers; no
app, no Kidgarten, no association account in between), which the present demo, one hop from payer
to school, cannot.

---

### S4. A class excursion paid in the currency each side holds (what only Dassie brings)

**Story.** The excursion company wants XRP; the class collected in dollars; one parent holds XRP.
Parents pay the teacher in dollars (one of them in XRP, converted on the way); the teacher pays the
company in XRP (converted on the way from dollars). Two currencies, two conversions, three
parties, no one holding anyone's money.

**Who is who.** Collection A as S3 (collector d9, USD). Collection B: collector **d7** (the
association node standing in as the excursion company, XRP, `c-assoc`), payer d9. d10 pays XRP into
A (conversion at d5, USD out); d9 pays 25 USD into B (conversion at d5, XRP out).

**Flow.** As S3, with B's obligation 25.00 USD-equivalent expressed in the collector's asset (XRP):
**the collector's asset is XRP**, so the obligation is, say, 50.00 XRP and the teacher's wallet
quotes in DSUSD (about 25.25 USD).

**Already handled.** The inbound leg is D4 (*runtime observation*, 25 USD, twice from clean); the
outbound leg (USD payer → XRP collector) is the mirror of D4, and routes the other way through the
same converter. The hubs, hops and conversion price are shown by the existing network view. **Not
run:** USD→XRP through d5 as a harness payment. *Inference:* the two directions rebalance d5's
inventory, since a conversion's price follows it (`node-economics.md`: 11–12 % at an unbalanced
start, +0.26 % balanced), so running D4 then the mirror is, if anything, gentler than D4 twice;
*untested*, and the 50 USD failure says conversion size matters (`s5-4-gate.md`).
**Needs new code:** fixtures only, as S3. **Rule change:** none; the obligation is in the
collector's asset, the existing rule (`money-rules.md` §1).

**Nearest demo scenario.** D4 (cross-asset), then its mirror, after D2.

**Effort.** 6–8 h on top of the S3 probe: one rehearsal per direction on a new network, a
decision which of the two the audience sees; allow a second rehearsal because converter state
changes between runs. Without S3's d9 receiver result it is blocked; fallback receiver d6 for A
(the school) is **not** a chain a teacher would recognise.

**Risks.** Technical: the unproven direction; the converter's price after a first conversion
(`demo-script.md`: "no warm-up payment across assets: each one moves the converter's price").
Money rules: a conversion's cost is unknown when the obligation is written (it is in the
collector's asset, so the payer pays the spread; the app shows the quote first, *source*
`demo-script.md` step 2). Custody: as S3; and Q12 (the front door sees secrets) is unchanged.

**What it adds.** The whole claim of the project in one picture: **three parties in three
roles, two currencies, one converter that none of them has to trust with their funds** (it holds
its own inventory only; peers' money is in holds and in flight, bounded, `connector.md`). Open
Payments alone cannot show the conversion; a bank-style custodian would hold the money at each hop.

---

### S5. Parents' association dues, forwarded to the school (a treasurer chain)

**Story.** The association (d7) collects dues in XRP from three parents, pays the school (d6)
its agreed share in dollars.

**Who is who.** Collection A: collector **d7**, XRP, payers d10 (XRP), d8/d9 (DSUSD, cross-asset).
Collection B: collector d6 (USD), one obligation, payer **d7**'s own wallet (a core node's page at
`https://d7.localhost:…/`, `Demo.wallet_page/1` handles core nodes).

**Already handled.** d7 as collector (D1, D3, D10: *runtime observation*); d6 as collector (D2);
a core node's wallet page is supported by `Demo.wallet_page/1` (*source*). **Not run:** d7 as an
Open Payments *payer*; its wallet page for consent (*untested*). Cross-asset payers into d7 are
shown (d10 → d7 is XRP to XRP; d8/d9 → d7 is DSUSD to XRP *untested*).

**Needs new code:** fixtures and the seed entry; possibly the payer's wallet address for d7
(`payers/1` reads it from the fixture's wallet list: a new wallet id for `w-assoc-xrp` as payer,
*inference*). **Rule change:** none.

**Nearest demo scenario.** D3's association leg and D2.

**Effort.** 4–5 h; no periphery-receiver risk, one new payer-side risk (d7 as a payer).

**Risks.** The association is a core node run by the same operator as the demo (d1-d7 are one
laptop), so "no custodian" is less convincing than with a teacher's own node (*inference*).

**What it adds.** An organisation-to-organisation payment under a person-to-organisation one.
Weaker story than S3 and S4, safer to run. Recommended as the fallback for S3.

---

### S6. The trip seat and the teacher's gift in one go (a split whose legs are a school and a teacher)

**Story.** A parent pays 25 USD for the trip and 5 USD toward the teacher's farewell present, as
one action on one screen; two payments leave, one to the school, one to the teacher.

**Who is who.** Split collection: leg `trip` collector d6 (USD), leg `gift` collector d9
(USD); payer d8. Both legs USD, so the legs share the asset as required.

**Already handled.** D3 ran this with an association leg and a school leg, one leg failing on
purpose and the school leg standing (*runtime observation*, `s5-2-d3.md`, `s5-4-gate.md`, twice
from clean). Independent legs and per-leg display (P11).

**Needs new code:** a fixture copy of `d3-split.json` with a different second leg; the leg wallet
mapping. **Rule change:** none. **Not allowed by the rules:** legs in different assets
(owner decision 8 Dec): a euro-parent paying a gift in XRP and a trip in USD is refused when the
split opens.

**Nearest demo scenario.** D3.

**Effort.** 2–3 h; needs the periphery-receiver probe for the teacher leg.

**Risks.** Low; custody as S1. **What it adds.** Little beyond D3: it replaces an association by
a person. A good *variation on a slide*, a weak reason to rehearse anything new.

---

### S7. Summer camp fees in instalments (the schedule case)

**Story.** A family signs up for a summer or scout camp in July and pays its 90 USD in three 30 USD
instalments on dates fixed in advance; the first falls due on signing. A sibling discount is
recorded as a waiver of 30 USD.

**Who is who.** Collector d6 (school, or a camp operator in the school's role), payer d8.

**Already handled.** Instalment schedules, "starts with a payment at signup", waivers taken off
the **latest** scheduled amounts first (so the 30 USD waiver removes the third instalment and what
is already due stays due), payments filling the oldest due amount first, a due date that blocks
nothing (P8, P10, P13, P18; `money-rules.md` §2, §3; `schedules.json` has `camp` cases,
`o-camp-on-a`, `o-camp-off-a`). *Runtime observation* only in property and fixture-replay tests
(`fixtures_test.exs`), **not on the network**.

**Needs new code:** a fixture and a screen showing the schedule and due-now per obligation (the
screens show due dates and overdue, *source* `demo-script.md`; whether they show the schedule was
not checked here, *untested*). **Rule change:** none.

**Nearest demo scenario.** D2.

**Effort.** 3–4 h with the screen check. **Risks.** None new.

**What it adds on its own.** Nothing a Dassie judge cares about: it shows the application's
bookkeeping, not the network. **Standalone: story only.**

**As a wrapper (the better use).** Instalments make S2 or S3 more realistic without a separate
run. In S3 the teacher collects camp fees in two instalments and pays the camp operator the
deposit after the first one lands: the first instalment funds the deposit, the second the balance.
That is two forwarding payments from the same wallet, and the second is a real-life reason for
the chain's "forwarded vs collected" link (Q-A). Added hours: about 2 (a schedule on the first
collection; *inference*). It adds a third use of d9's wallet, so keep one collection on it at a
time (Q8, gap 4).

---

### S8. A refund for a child who cannot go (money back to the family)

**Story.** A family cancels; the school waives half and pays the other half back to the parent's node.

**Who is who.** Collector d6 pays out to d9 (or d8).

**Already handled.** Cancellation, waivers and "what to retain or refund is recorded as a waiver and,
if money goes back, a separate outgoing payment" (`money-rules.md` §3). **Rule status:** refunds
and their outgoing payments are explicitly **outside the rules** (§7: "tracked against the original
receipt, authorised by the wallet's holder, outside these rules"). The harness has no outgoing
payment from a collector (*inference*: `demo.ex` and the screens only create incoming payments and
approve them from a payer's wallet; the reverse direction would be a new collection with the
school as payer, as S3 does, which works mechanically but links nothing to the original receipt).

**Needs new code or a rule:** a refund object tied to a receipt, an authorisation rule, a screen;
all owner decisions. **Effort.** 10+ h and a rule change; not feasible by Thursday. **Risks.**
Money rules (new), custody questions Q9, Q10 (who is the owner of an organisation's wallet).
**What it adds.** Real life's commonest awkward case. **Reject for the demo;** keep as a question.

---

## Gaps all chains share

*Inference* from reading `money-rules.md` and `demo.ex`:

1. **Nothing links collection B to collection A.** A forwarded amount is typed into B's fixture.
   The app cannot say "the teacher forwarded all of what she collected" or notice a shortfall.
   (Owner question Q-A.)
2. **Conversion cost falls on the forwarding payer.** An obligation is in the collector's asset
   (`money-rules.md` §1), so a teacher who forwards across assets pays the spread herself and may
   end with less than she collected. Whose cost that is, is not a rule. (Q-D.)
3. **A person's wallet is also the pool.** The teacher's node receives from parents and pays out,
   on one balance and one hub account; the node's books do not separate the two (`custody-questions.md`
   Q5, a core node's books; for a periphery node, *not found*).
4. **The demo's d9 is both the teacher and Parent 2.** Fixtures reuse one node for two roles
   (`directory.json`, `c-teacher` note). Two collections on one wallet trigger Q8's shared-wallet
   rule. For the demo, one collection on d9 at a time.
5. **Every new scenario has run zero times.** The demo's own claim is "five were run twice from
   clean, the others once" (`demo-script.md`, close). A scenario added now would have at most
   one rehearsal before Friday and must be described as such.

## Owner's answers, 15 Dec 2026

Decided after the note was written; the questions below stay as asked.

- **Q-A:** no link between collections. A forwarded amount stays a separate collection; the app does
  not show "collected versus forwarded".
- **Q-B:** one wallet may be the collector of one collection and the payer of another.
- **Q-C:** no refunds in the rules for now.
- **Q-D:** the forwarding payer bears the conversion cost, as today. The owner's note: inside an
  organisation a teacher and a kindergarten usually use the same currency, so a forwarding chain
  rarely converts; S4's two conversions stay a slide.
- **Q-E:** progress only: the target is progress, not escrow, and the app says nothing more about a
  missed target.
- **Q-F:** one asset per collection, as today.
- **N1:** added as an open question, Q18 in `custody-questions.md`.

## Questions for the owner (not decided here)

- **Q-A.** Should a collection be able to record that it *forwards* what another collected (a link,
  and a "forwarded vs collected" difference shown)? Today: no object for it. A new rule.
- **Q-B.** When one wallet is the collector of a trip collection and the payer of a forwarding
  collection, is that always allowed? (*Inference:* yes under P9 and Q8; confirm.)
- **Q-C.** Refunds: should the rules gain an outgoing-payment object tied to a receipt? (`money-rules.md` §7.)
- **Q-D.** Who bears conversion cost when an intermediary forwards across assets, and should the
  obligation be written in the payer's asset or the collector's? Today: the collector's.
- **Q-E.** Fundraiser target not reached: does the app say anything beyond "progress"? (§5: outside the rules.)
- **Q-F.** Should a fundraiser pledge in one asset and receive in another be allowed? Today the
  split rule refuses legs of different assets; a single collection has one.
- **N1 (custody, new; add to `custody-questions.md` if the owner agrees).** When a person (a parent,
  a teacher) receives others' contributions on a node they own and forwards them, are they holding
  funds for others in any sense that matters, and does the answer depend on the amount, the
  time held or who asked them to collect? *Not covered by Q1–Q17, which concern hosts and hubs.*

## Recommendation

*Judgment, labelled inference; the demo is Friday and the live script is already rehearsed twice.*

**Build one, in the smallest form: S3, with S5 as its fallback, and only if the probe passes.**
Order of work (all before Thursday evening, none touching the ten-minute script):

1. **Probe, 1–2 h, first** (*done 15 Dec, passed; see the topology section*): with the network started as for a rehearsal, one 1 USD payment from d8
   into d9's `/pay/dsusd` through the harness (or `stream_pay.ts`), to settle whether a
   periphery node receives. *If it fails:* S3 and S1, S2, S6 are all off; do S5 (association as
   treasurer) or nothing.
2. **S3 as a fixture-only second collection, 6–8 h,** shown as an optional **two-minute extension of
   step 1** or an answer to a question after the demo, never in the five-minute cut. Forward 50 or 75,
   not 100.
3. **S4 as a slide**, not a run: the picture of two currencies and two conversions with the D4
   evidence for one direction and a line saying the other direction is untested. If the probe and S3
   went well and time is left on Thursday, one run of the mirror payment (+3 h) is a bonus.

**Leave as a story on a slide:** S1 (birthday kitty), S2 (supply fund) and S6 (a split with a
teacher): each is S3's receiver question with a different fixture, so one successful probe
supports all three as "the same engine, with a person as collector", labelled untested. S7 (camp
instalments): the rules and tests cover it and the network does not matter; as a wrapper around S3
it is an optional extra, not a rehearsal of its own.

**Reject for now:** S8 (refunds): it is a rule change and an outgoing-payment feature, both the
owner's decisions, and it cannot be shown without them. Also reject adding any scenario to the
**ten-minute live script**: it has run twice from clean; an untested addition there risks the
five criteria's "working demo" for a gain the slide delivers.

**Why this order.** S3 shows the one thing the current demo cannot: money passing through a
person's own node and on, each hop consented by its owner, with nobody holding it for them. S4 is
the Dassie-only picture but its unproven direction is a live risk, so it stays a slide unless time
allows. The probe is cheap and decides three scenarios at once.
