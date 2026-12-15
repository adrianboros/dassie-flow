# Demo script, 18 December 2026

**Eight minutes**: a core that is never dropped (the question, D2, D4, D7, the close) and three
**skippable modules**, each a recording of an earlier run (the chain, D10, D9/F2). The times below
assume the **deck** ([`presentation/`](presentation/README.md)) with every recorded scene played at
**2×**; the spoken lines are not sped up, and each slot counts them at about 150 words a minute
(*inference*: a read-aloud pace, not timed with the presenter). With all three modules the path is
**8:00 exactly**; the skip rule below keeps it there when anything runs long. The ten-minute script
of 14 December is kept unchanged as the [appendix](#appendix-the-ten-minute-script-14-december).
The start on the morning is [`demo-checklist.md`](demo-checklist.md); the module recordings are
[`evidence/demo-v2-recordings.md`](evidence/demo-v2-recordings.md).

## What the audience sees: live, or a recording

| Part | Deck path (the times below) | Live path (network running) |
|---|---|---|
| Question, topology, close | slides | slides |
| D2, D4 | **replay of a recorded run**: run 2 of the run-through, 14 Dec ([`evidence/s7-2-run-through.md`](evidence/s7-2-run-through.md)); the view's banner says "REPLAY OF A RECORDED RUN · not live" | **live**: the phone (Simulator) and the network view in a desktop browser, as in the appendix |
| D7 | slide with the run-through's terminal output | the slide, or the probes typed live in the terminal |
| Chain, D10, D9/F2 | **always recordings** of runs made on 15 December; each module slide carries a yellow badge "Module · a recording of an earlier run (15 Dec 2026), played at 2× · not live", and the view's banner says replay | the same recordings: switch the right-hand window to the deck (`http://localhost:8765/presentation/#7`) |

Say it once, at the first module: **"What follows are recordings of earlier runs on the same
network, played at double speed."** The close's "working demo" line has two versions, one per path.

## The 8-minute path (deck, recorded scenes at 2×)

Press **2** at the start of D2 and D4 (they open at 1×, as before); the modules open at 2×. Space
plays and pauses; pause on a line that needs more time than the video gives.

| Slot | Slide | Length | Recording at 2× | Spoken (about) |
|---|---|---|---|---|
| 0:00 – 0:35 | Title, the question | 0:35 | — | 80 words |
| 0:35 – 0:45 | The network | 0:10 | — | 25 words |
| 0:45 – 2:05 | **D2** the collection | 1:20 | 1:01.5 (video 0–123 s) | 140 words, two pauses |
| 2:05 – 3:00 | **D4** another currency | 0:55 | 0:44 (video 123–211 s) | 90 words |
| 3:00 – 3:50 | **D7** the front door | 0:50 | — | 115 words |
| 3:50 – 4:55 | **Module: D10** the fundraiser | 1:05 | 1:02 (video 6–130 s) | 60 words, over the video |
| 4:55 – 5:55 | **Module: the chain** (S3 part B) | 1:00 | 0:52.5 (video 165–270 s) | 70 words, over the video |
| 5:55 – 7:20 | **Module: D9/F2** Kidgarten's node stops | 1:25 | 1:21 (video 9–402 s with two labelled cuts, 5 s per cut card) | 85 words, over the video and the cards |
| 7:20 – 8:00 | What the network does · the five criteria | 0:40 | — | 95 words |

Core alone (no module): **4:30**. Recorded-scene lengths are *runtime observations* of the deck
(`node presentation/check-scenes.mjs` prints them; the browser runs are in
[`evidence/demo-v2-recordings.md`](evidence/demo-v2-recordings.md)).

## The skip rule

- **The core is never dropped.** Modules are dropped in this order when time is short: **D10
  first, then the chain, D9/F2 last** (D9/F2 answers the question "what if Kidgarten's node
  fails?", so it stays longest).
- **At each module slide, look at the clock** (the presenter's own timer, started at the title):
  play the module only if the clock is at or before its **latest start**; otherwise press **S**.

  | Module | Latest start | Planned start |
  |---|---|---|
  | D10 | 3:50 | 3:50 |
  | Chain | 4:55 | 4:55 |
  | D9/F2 | 5:55 | 5:55 |

  The close must start by **7:20**. With all three modules there is no slack: a core 10 s late
  drops D10, and the rest then runs early.
- **Keys:** **S** skips a module (on a module slide: to the next slide; on the slide before a
  module: over it); **C** jumps straight to the close from anywhere; **1 / 2 / 4** set the speed;
  **R** restarts a scene. Inside D9/F2, Space during a cut card ends the card at once.
- **Live path:** run live, D2 and D4 take about 1:30 longer than the deck (*inference*, from the
  run-through: the screens alone took about 3:30 in run B against 1:45 at 2×). The clock then
  reaches D10 at about 5:20: by the rule D10 and the chain are skipped and D9/F2 plays (start by
  5:55) or the close follows. If the owner gets more time, the latest starts move by the same amount.

## What is said

### 0:00 – 0:35 · The question (title, then *The question*)

> "Kidgarten is an app for schools and parents. Our question: can an app like this collect money
> for a school trip on Dassie, with every parent's money staying in a node the parent controls,
> and Kidgarten never holding it? Everything you will see ran on a real Dassie network on one
> laptop, with test money and made-up families. On the left a parent's phone; on the right what
> the network does."

### 0:35 – 0:45 · The network

> "Kidgarten's node in the middle converts and forwards; the school receives dollars; three parents
> run their own nodes at home behind Kidgarten's front door; two hubs settle on a test ledger."

### 0:45 – 2:05 · D2, the collection (press 2, then Space)

> "The school asks each family for 25 dollars; the list lives in the app." — "The app asks the
> school's node for a payment request and the parent's node for a quote." — at the wallet, **pause**:
> "Kidgarten cannot approve this. The parent approves in their own wallet, on their own node, up to
> this amount." — packets: "The parent's node pays through Kidgarten's node to the school's, in
> packets of at most ten cents, settling over a hub." — paid, **pause**: "The app credits a family
> only when the school's node says the money arrived. Reminders are recorded, never sent."

### 2:05 – 3:00 · D4, another currency (press 2, then Space)

> "This family holds XRP; the school takes dollars. Before approving, the parent sees the price and
> the rate." — packets: "Kidgarten's node converts as the packets cross it: about a quarter of a
> percent over the test rate." — "What doesn't work: one 50-dollar cross-currency payment times out
> here, so the app keeps them at 25."

### 3:00 – 3:50 · D7, a parent's address under the front door

> "The parents' nodes have no public name; Kidgarten's front door gives each an address under its
> domain. Every answer through it is signed by the parent's node, so a door that rewrites an answer
> is caught, if the client checks. The Elixir Open Payments SDK, the one client we ran, did not check. The door holds no key
> and cannot approve anything, but it sees every incoming payment's secret: Dassie's own design text
> says an operator also on the payment's path could keep payments from clients that don't check. So
> the app should check signatures, and say what Kidgarten can see."

### 3:50 – 4:55 · Module: D10, a fundraiser with a target (skip first)

Story: *a parent pays a 20 XRP pledge towards a 1,000 XRP class target, and the app counts only what
arrived.*

> "What follows are recordings of earlier runs, played at double speed. A class fundraiser with a
> target of 1,000 XRP. A parent pays a 20 XRP pledge from their own node to the association." — at
> the end: "Twenty of a thousand, two percent, one contribution. The 990 pledged and not paid are
> shown apart, never as progress."

On screen at the end (*runtime observation*, 15 Dec): 20.00 XRP received of 1,000.00, 2 %, 1
contribution, 990.00 XRP pledged not paid. Only pledge o-d10-01 has a payer node.

### 4:55 – 5:55 · Module: the chain, part B (skip second)

Story: *the teacher's wallet, having collected 50 USD from two parents, forwards it to the
kindergarten as the class deposit.*

> "Parents paid the teacher: 25 dollars each, one of them from XRP. Now the teacher's own wallet pays
> the kindergarten the 50-dollar deposit. For the network, two ordinary payments; the teacher's
> wallet collects in one and pays in the other. The app does not link them: the 50 is typed in, and
> nothing checks it against what was collected. And someone collecting and forwarding others' money
> is an open custody question."

On screen (*runtime observation*): approval "up to $55.55" for 50.00; totals A 50.00 / B 50.00.
Part A is in the same recording (video 0–165 s) for questions.

### 5:55 – 7:20 · Module: D9/F2, Kidgarten's node stops mid-payment (skip last)

Story: *Kidgarten's node is killed while a parent pays; the payment waits, and finishes at exactly
25.00 USD when the node is back.*

> "What if Kidgarten's own node fails in the middle of a payment? We kill it eight seconds in." — at
> the first cut card: "The payment is stuck, not failed: part has arrived, the family is not counted
> as paid, and the rest is still in the parent's node. We leave out about three minutes here." — at
> the second card: "We restart the node by hand; it rejoins its peers." — at the end: "The payment
> finishes by itself, at exactly 25 dollars, once. Honest note: the parent's screen only says it is
> waiting; it does not say why."

The cuts are visible: the video pauses, a dashed card labelled "Cut · explanation, not an
observation" says what is left out and the times, and the clock jumps. The view log is never
reordered: after a cut the view applies the skipped events in their order.

### 7:20 – 8:00 · Close

> "The network performs: it routes, converts, settles and signs. The app keeps the list and the
> totals, and simulates reminders." — **Usefulness:** "a collection, a fundraiser, a chain and a
> handoff for the team that builds this into a community app." **Working demo** (deck path): "what
> you saw are recordings of live runs on this laptop; the core ran end to end twice from clean"
> (live path: "the collection you saw ran live"). **AI craft:** "about thirty Claude sessions, each
> phase ending with an AI review and an adversarial gate." **Reusability:** "contract, money rules,
> fixtures, verifier, network view, Apache-2.0." **Cost:** "spend recorded every session." "And it's
> built on Dassie."

## Appendix: the ten-minute script (14 December)

Kept as it was rehearsed. Its headings are one level down; nothing else changed.

About **ten minutes**, live, with a **marked five-minute cut** (the collection alone) and one
closing minute on the judging criteria. The recording made at the run-through is the fallback if
the live network will not start: [`evidence/s7-2-capture/`](evidence/s7-2-capture/). The script ran
end to end twice from clean on 14 December ([`evidence/s7-2-run-through.md`](evidence/s7-2-run-through.md));
the start on the morning is [`demo-checklist.md`](demo-checklist.md).

The story: **a school trip collection.** A parent pays their share from their own Dassie node; a
second parent pays in a different currency; and we look at the parent's address, which sits under
Kidgarten's front door, to see what Kidgarten can and cannot do with it. Scenarios D2, D4 and D7
of [`report.md`](report.md). Everything is test money on a local network with synthetic families.

Expected figures below come from earlier runs and are marked with their evidence; the run-through
saw the same quotes on both runs (25.252525253 USD and 50.509192259 XRP). On the day the amounts
paid may differ in their last digits.

### The screen

| Where | What | Address (offset 24000) |
|---|---|---|
| Left: the **iOS Simulator** (iPhone, Safari) | the app's screens at phone size; tab 2 is the parent's own wallet | `https://localhost:4443/` |
| Right: a **desktop browser** window (Safari or Chrome, not the Claude app's browser pane) | the **network view**: nodes, packets hop by hop, hubs and ledger lines | `https://localhost:4443/view` |
| Behind, one terminal | for D7 only, font enlarged | `harness/s5-3-front-door/` |

Who is who (*source*, [`notes/demo-network.md`](notes/demo-network.md)): **d5** is the Kidgarten
node (holds XRP and dollars, converts); **d6** the school (receives dollars); **d8, d9, d10** three
parents on their own periphery nodes behind Kidgarten's front door, d9 paying dollars, d10 paying
XRP; **d1–d4** validators of two settlement hubs on a fake XRP Ledger.

### Before the audience arrives (about 15 minutes)

From [`notes/running-the-dev-network.md`](notes/running-the-dev-network.md), "The demo network,
from clean". Each step's check is what earlier runs showed.

1. **Port 443:** `lsof -nP -iTCP:443 -sTCP:LISTEN` must print nothing. On this machine a Docker
   container of another project has held 443 before; stopping it is that project's owner's call.
2. **A new state directory** and the network, offset 24000:
   `node --run dev -- --scenario kidgarten-demo --state-dir "$STATE" --port-offset 24000 --no-proxy --headless --no-watch --dassie target/debug/dassie`.
   Check the first `starting` line says **`kidgarten-demo`**: without the fake ledger binary the dev
   server silently starts `two-nodes`.
3. **The loopback forwarder:** `node harness/dev-443-forwarder/forward-443.ts ../dassie-demo 34300`.
4. **Wait for ready:** `kidgarten-demo is running`, then `d5 status` with `peers: 5` and two hubs
   "4 of 4 validators answering"; `d9` and `d10 status` listing `…kidgarten.localhost/` first and
   `Relay … connected`. Then wait until the parents' routes reach d6 (owner RPC `listRoutes` on d9 and
   d10): a first quote right after start failed with "no route" and passed nine seconds later.
   **No warm-up payment across assets**: each one moves the converter's price.
5. **The harness:** from `harness/orchestrator`, `ORCH_DEMO=1 ORCH_STATE=… ORCH_OFFSET=24000
   ORCH_TODAY=2026-12-17 mix phx.server` (with `ORCH_NV_FEED` and the feed started, as its README says).
6. **The Simulator:** the dev CA trusted (`xcrun simctl keychain <udid> add-root-cert …`); Safari at
   `https://localhost:4443/`; first close Safari's old tabs; tab 2 left open at d9's wallet
   `https://localhost:29009/` and tab 3 at d10's wallet `https://localhost:29010/`, **both logged in
   now**, with the dev passphrases from Dassie's public dev table (wait for each page to load before
   typing: a phrase typed into a loading page was lost, `evidence/s7-2-run-through.md`). **Open the view page last**, after the
   harness started (a page from an earlier run shows nothing of a new one).
7. **For D7**, in the terminal, the stand-in dishonest door already running in `body` mode on a
   spare port (`MODE=body node tamper-door.ts …`, as [`harness/s5-3-front-door/README.md`](harness/s5-3-front-door/README.md)
   says), and the two probe commands typed into history.

### The script

Times are cumulative. **[CUT]** marks what the five-minute version skips.

#### 0:00 – 0:45 · The question

> "Kidgarten is an app for schools and parents. The question we asked: can an app like this run a
> node on Dassie and collect money for a school trip, where every parent's money stays in a node the
> parent controls, without Kidgarten ever holding it? Everything you see is a real Dassie network on
> this laptop, with test money and made-up families. On the left is a parent's phone; on the right,
> what the network does."

On screen: the app's home, four collections; the network view with its nodes idle.

#### 0:45 – 4:15 · Step 1, the collection (D2)

| Time | On the phone | On the view | Said |
|---|---|---|---|
| 0:45 | Organiser screen, *School trip*: 20 families, 600.00 USD owed, **0 paid**; families overdue as of 17 Dec | idle | "The school asked each family for 25 dollars. The collection, the families and what each owes live in the app: that part is the app's own bookkeeping." |
| 1:15 | Family f02's pay page: 25.00 USD, payer's wallet `zlaagg2u….kidgarten.localhost` | | "This family's wallet is their own node. Its address sits under Kidgarten's domain; we come back to that." |
| 1:35 | *Review and pay*: "Your wallet quoted 25.25 USD for 25.00 USD …" (quote 25.252525253, [`evidence/s5-6-runs.md`](evidence/s5-6-runs.md)) | a quote line | "The app asked the school's node for a payment request, and the parent's node for a quote." |
| 1:55 | Tab 1: the front door's waiting page. Switch to **tab 2, the parent's wallet**: "Up to $ … They receive $ 25.00 … One payment request at d6.localhost:…"; **Approve** | consent line | "Kidgarten cannot approve this. The parent approves in their own wallet, on their own node. The app gets a permission limited to this amount." |
| 2:30 | Wallet's **Back to …** link (or the waiting page moves on) → "Sending" | packets **d9 → d5 → d6**, hub lines in the dollar hub | "Now the network pays: the parent's node sends to Kidgarten's node, which forwards to the school's. Hundreds of small packets: no packet carries more than ten cents. The nodes settle with each other over a hub on the ledger." |
| 3:00 | Payment done (under 30 s of packets in earlier runs); organiser: **25.00 USD received, 575.00 still due, 1 of 20 paid** | ledger transactions as the school withdraws | "The app credits a family only when the school's node reports the money arrived, never on the payer's say-so." |
| 3:30 | *Record reminders* for the unpaid families: "Reminders recorded for 19 families (**not delivered**: no message channel in this demo)" | | "Reminders are the app's: recorded, not sent. The network has no part in them." |
| 3:50 | Back to home | | "That's a group collection: the app keeps the list, the network moves the money between nodes that the school, the parents and Kidgarten each control." |

Evidence: [`evidence/s4-3-d2.md`](evidence/s4-3-d2.md), [`evidence/s5-6-runs.md`](evidence/s5-6-runs.md).

> **Optional, a third payer (+1 min):** before f02, family **f01** pays **45.00 USD** (two children,
> one discounted) from **Parent 1's node, d8** (tab of its own, logged in beforehand): quote
> 45.454545455 USD, paid in about 29 s, packets **d8 → d5 → d6**. Then f02 as above; the organiser ends
> step 1 at **70.00 USD, 2 of 20**, and step 2 at **95.00 USD, 3 of 20**. Ran once from clean on 14
> December with all three payers (`evidence/s7-2-run-through.md`, "Three live payers").

> **Five-minute version:** after 4:15 go straight to [the close](#915--1000--close-the-five-criteria),
> shortened to 45 seconds (one sentence per criterion).

#### 4:15 – 6:45 · Step 2, a contribution in another currency (D4) **[CUT]**

| Time | On the phone | On the view | Said |
|---|---|---|---|
| 4:15 | Family f03's pay page: 25.00 USD, from Parent 3, whose node holds **XRP** | | "This family holds XRP, but the school takes dollars." |
| 4:35 | *Review and pay*: "Your wallet quoted ≈50.5 XRP for 25.00 USD: ≈2.02 XRP per USD. You approve up to …" (50.509 XRP, `s5-6-runs.md`) | quote line | "Before the parent approves, the app shows the price and the rate: the wallet's own consent shows only a total." |
| 4:55 | Tab 3: **d10's wallet** (`https://localhost:29010/`, already logged in), approve; Back link | consent line | |
| 5:20 | Sending (about 27 s) | packets **d10 → d5** on the XRP hub and **d5 → d6** on the dollar hub; both hubs move; deposits and withdrawals on the ledger | "Kidgarten's node converts XRP to dollars as the packets cross it. With its inventory balanced, this cost about a quarter of a percent over the test rate, with default charges." |
| 6:00 | Organiser: **50.00 USD received, 2 of 20 paid** | | "That is a Dassie network doing something Open Payments alone does not: a node in the middle converting and settling." |
| 6:20 | | | "What doesn't work: one 50-dollar payment fails here. The converter's price moves faster than the quote allows, and the payment runs out of time. So the app keeps cross-currency payments at 25." |

Evidence: [`evidence/s5-1-d4-balanced.md`](evidence/s5-1-d4-balanced.md), [`evidence/s5-4-gate.md`](evidence/s5-4-gate.md).

#### 6:45 – 9:15 · Step 3, a parent's address under the front door (D7) **[CUT]**

| Time | On screen | Said |
|---|---|---|
| 6:45 | Phone: f03's page, the wallet address `https://uq3bwexk….kidgarten.localhost/pay/xrp` | "The parents' nodes run at home, without a public name. Kidgarten's front door gives each one an address under its domain and passes requests through." |
| 7:05 | Terminal: `node probe.ts …` through the real front door: each answer **verified** against the node's key | "Every answer is signed by the parent's own node. The node ID is in the address, so anyone can check it." |
| 7:35 | Terminal: the same probe through the stand-in **dishonest door** (`body` mode): **refused** by the verifier. Then `elixir resolve.exs` through it: the SDK accepts `authServer: https://attacker.example/gnap` | "A door that changes an answer is caught, if the client checks. The Elixir SDK, the one client we ran, doesn't check." |
| 8:15 | Phone: back on tab 2 for a second: approvals happen on `localhost`, never through the door | "The front door has no key of any node and cannot approve a grant: approval happens in the parent's own wallet." |
| 8:35 | | "But it is not harmless. It sees the secret of every incoming payment, and Dassie's own design says that an operator who also sits on the payment's path, as Kidgarten's node does here, could keep incoming payments from clients that don't check signatures. We didn't run that; it's Dassie's own text. So Kidgarten's app should check signatures, and say what it can see." |

Evidence: [`evidence/s5-3-d7.md`](evidence/s5-3-d7.md); the caveat: `spec/designs/periphery.md` and
[`notes/keys-and-custody.md`](notes/keys-and-custody.md) §5.

#### 9:15 – 10:00 · Close: the five criteria

> - **Usefulness:** "A school collection, a split, a fundraiser, a direct payment, each with every
>   participant on their own node; and a handoff for the team that will build payments into a
>   community app: the interface it needs, what to reconcile on, and what to watch."
> - **Working demo:** "What you saw ran live. Five scenarios were each run from clean networks
>   twice more; the others ran once, and the report says which."
> - **AI craft:** "Thirty Claude sessions, the model picked by where a mistake would be silent. Every
>   phase ended with an AI code review and an adversarial gate; the gates caught what the sessions
>   overstated, and every session wrote down what the AI got wrong."
> - **Reusability:** "The adapter contract with its JSON Schema, the money rules with property tests,
>   the fixtures, the signature verifier, the network view, the demo scenario patch, three upstream
>   issues, all Apache-2.0."
> - **Cost awareness:** "Spend was recorded every session: about 27 dollars of usage credits by the
>   14th and 86 percent of one seat's weekly limit, account-wide. Per-session cost isn't reported by
>   the tool, and the report says so."
> - "And it's built on Dassie."

### Optional extension: the chain (S3), after step 1 or as an answer to a question

**Optional. Not in the five-minute cut. The ten-minute script above is unchanged.** Rehearsed twice
from clean on 15 December 2026 ([`evidence/s3-chain-build.md`](evidence/s3-chain-build.md)).

**Setup:** start the harness with `ORCH_CHAIN=1` on a **new state directory** (home then shows six
collections, S3a and S3b at the end), with d8, d9 and d10 wallets logged in beforehand. One wallet
collects on one collection at a time, so do not run it on the same network as a step that uses d9
as collector; reset (below) if the ten-minute script ran first.

**Time (runtime observation):** all three payments took 2 min 35 s and 2 min 56 s on the phone. That
**does not fit two minutes**. What fits: **S3b alone** (about 55 s: the teacher's wallet pays the
school 50 USD) plus the totals, about 1 min 30 s, or S3a with one payer plus S3b, about 1 min 40 s.
Say which you show before starting.

**What to say:** "Parents pay the teacher; the teacher forwards the sum to the school. For the
network it is two ordinary payments, and the teacher's wallet is a payer in one and a collector in
the other. The app does not link the two: the forwarded amount is typed in, and the app cannot
check it against what was collected. And a person who collects and forwards others' money is an
open custody question."

**Reset:** stop everything as in the reset below, then start again with a new state directory and
`ORCH_CHAIN=1`.

### Reset between steps

- **Between steps 1 and 2: nothing.** The same network carries both: a dollar payment forwarded by
  d5 does not move its conversion price. D2 then D4 ran in that order on one network (*runtime
  observation*, `s5-6-runs.md`). Tap *home* on the phone; leave the view running.
- **Between steps 2 and 3: nothing.** D7 reads addresses and changes no money.
- **Between rehearsals or after a failure:** stop everything (`kill -TERM "$(cat "$STATE/dev.pid")"`,
  the forwarder, the harness, the feed), start again with a **new state directory**, and reload the
  view page after the harness is up. A hub scenario starts from scratch on every start (*source*,
  [`notes/demo-network.md`](notes/demo-network.md)); allow about 3–4 minutes to ready.

### If something goes wrong

| What | Do | Why (evidence) |
|---|---|---|
| A cross-asset amount above 25 USD | never type one; f03's obligation is 25.00 | a single 50 USD payment failed at its deadline twice (`s5-4-gate.md`) |
| A cross-asset payment fails part-way | tap **Ask my wallet for the rest**: the rest pays into the same request | done on a network: 6.23 then 18.77, paid 25.00 ([`evidence/s5-1-harness-gaps.md`](evidence/s5-1-harness-gaps.md)) |
| "There is no route to the recipient" on the first quote | wait ten seconds, tap *Ask my wallet again* | the parent's routes arrive after ready (`notes/running-the-dev-network.md`) |
| The waiting page does not move on | use the wallet's **Back to …** link; it carries the same proof | the Claude app's browser pane blocks the page's status checks; use Safari ([`evidence/s5-1-harness-gaps.md`](evidence/s5-1-harness-gaps.md) H4) |
| 401 from the receiver | the 443 forwarder is not running, or 443 is taken | [`harness/dev-443-forwarder/README.md`](harness/dev-443-forwarder/README.md); `s5-4-gate.md` |
| Port 443 held by a Docker container of another project | ask its owner before stopping it; otherwise demo from the recording | `harness/dev-443-forwarder/README.md` |
| The network starts `two-nodes` | the fake ledger binary is missing: build it, start again | `notes/running-the-dev-network.md` |
| The view page shows nothing | reload it (a page left from an earlier run shows none of a new one) | [`harness/orchestrator/README.md`](harness/orchestrator/README.md) |
| The passphrase field loses its first character | check the field before submitting | [`as-built/s5-6.md`](as-built/s5-6.md) |
| The network or harness will not start | show the **recorded runs** in the static view (`network-view/index.html?log=…` with [`evidence/s5-6-logs/d2-run.jsonl`](evidence/s5-6-logs/d2-run.jsonl) and `d4-run.jsonl`; nothing else needs to run), and the run-through recording | `s5-6-runs.md`, [`network-view/README.md`](network-view/README.md) |

### What is said, and what is not

- **The network performs:** sending (STREAM packets over ILP), routing through Kidgarten's node,
  converting XRP to dollars, settling over hubs and the (fake) XRP Ledger, signing every answer.
- **The app simulates:** the collection, families, amounts owed, due dates, totals and reminders
  (recorded, not delivered). Never say a reminder was sent.
- **Never claim:** real money, a public network (this is a local network on a fake ledger), that the
  front door is harmless, that a node restored from its phrase can pay again (one try did not), or
  that 11–12 % is what a conversion costs (that was the unbalanced start).
