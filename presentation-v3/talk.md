# Dassie Flow: the talk

For the person speaking. The speaker notes in `index.html` (press N) hold the same words slide by
slide; this file holds the story in one piece, what to know before speaking, and the questions a
judge may ask. Every fact carries its source file in brackets, so you can check it. The three
labels are *source* (Dassie's spec or code), *inference*, and *runtime observation* (a run, with its
evidence file). Everything is test money. Paths are relative to the repository root.

## Know this before you speak

**What Dassie is.** Software that lets a person or an organisation run their own payment node on the
Interledger network. A node holds its owner's money and talks to other nodes. Nodes that are
neighbours settle up with each other through shared account books called hubs. Open Payments is the
interface every Dassie node serves: it is how someone asks for a payment and approves it. What
Dassie adds is underneath: nodes that route, convert and settle. [report.md §1]

**Why this experiment.** One question: can an application provider, here a made-up school app called
Kidgarten, run a Dassie node and move community payments across nodes that other people control,
without taking custody of its users' funds? [report.md, opening] The running example is a school
trip: the school asks each family for 25 dollars. [demo-script.md]

**How it was run.**
- *The network.* One laptop, a local network of Dassie nodes called `kidgarten-demo`. Kidgarten's
  node (d5) converts and forwards. The school (d6) takes dollars, the parents' association (d7)
  takes XRP, and three parents (d8, d9, d10) run their own nodes behind Kidgarten's front door.
  [notes/demo-network.md; demo-script.md "The screen"]
- *The two hubs and the fake ledger.* Two settlement hubs, one for XRP and one for a test dollar,
  each with four validators, on Dassie's fake XRP Ledger. No public testnet, no real money.
  [report.md header and §14]
- *The app.* A harness, not a product. It keeps the list of families, what each owes, due dates and
  totals. It credits a family only when the school's node reports the money arrived. It records
  reminders and never sends them. [report.md §7]
- *The wallets.* Each parent's node serves its own wallet. The parent approves there, not in the
  app. The app receives a permission, a grant, limited to the amount. [report.md §4, "Integrator"]
- *The recordings.* D2 and D4 replay the 14 December run-through (recorded on the Simulator, the
  network view following the video's clock). The three modules replay runs made on 15 December.
  Everything on the deck is a recording except the front-door checks, which can be typed live.
  [demo-script.md "What the audience sees"; evidence/demo-v2-recordings.md]
- *The phone colours.* On this deck's overlay a green frame is a node's own screen and blue is the
  app. They are an explanation read from the video, not logged events. [presentation-v3/index.html,
  note under D2]

**The Open Payments calls in one payment, in order.** IP is an incoming payment (the school's
payment request); OP is an outgoing payment (the parent's). The sequence is the harness's, as the
D2 run logged it. [notes/adapter-contract.md §5.1, §6.1–6.4; evidence/s4-3-d2.md]
1. *The payment request, at the school's node.* GET the school's wallet address; POST /grant for IP
   access (create, read, list, complete), which a Dassie node gives at once, asked only the first
   time; POST /incoming-payments with the amount, an expiry and metadata `attemptId`.
2. *The quote, at the parent's node.* GET the parent's wallet address; POST /grant for `quote:create`,
   given at once; POST /quotes with the IP's URL. The answer holds the debit amount (25.252525253
   USD for D2; 50.509192259 XRP for D4). The app shows it to the parent before they approve.
3. *The permission.* POST /grant, interactive: `quote:create` and OP create/read, with a debit
   limit of the quote plus 10 %, a redirect start and a redirect finish. It returns an interact
   URL. The parent approves in their own wallet, outside the protocol. The finish redirect brings
   `interact_ref` and a hash; the app checks the hash, then POST /grant/continue returns the access
   token.
4. *The payment.* Read the IP afresh, POST /quotes again (a Dassie quote lasts 5 minutes), POST
   /outgoing-payments from that quote. The node then sends the packets over ILP.
5. *Watching.* Dassie pushes nothing, so the app polls GET OP and GET IP. It credits the family only
   when GET IP at the school shows `receivedAmount` has reached `incomingAmount`. The OP's own
   `sentAmount` stays below its debit (STREAM's 1 % margin) and is not used.
[notes/adapter-contract.md §6.1, §6.3, §6.4; occ-handoff.md §2–3]

**What each scenario proves.**
- *D2, the collection:* a family pays 25.00 USD from its own node; consent happens in its own
  wallet; the app counts only what the school's node reports. Quote 25.252525253 USD, 17 s of
  packets, d9 → d5 → d6, 1 of 20 paid. [evidence/s7-2-run-through.md]
- *D4, another currency:* a family holding XRP pays the school in dollars; Kidgarten's node converts
  on the way. Quote 50.509 XRP; sent about 50.12–50.13 XRP, a quarter of a percent over the test
  rate. [evidence/s7-2-run-through.md; evidence/s5-1-d4-balanced.md]
- *D7, the front door:* every answer through the real door verified against the parent's node key;
  a stand-in dishonest door was refused by our verifier four ways, and the Elixir Open Payments
  SDK (the only client run) accepted the forgeries. [evidence/s5-3-d7.md]
- *D10, the fundraiser:* 20.00 of 1,000.00 XRP, 2 %, one contribution, 990.00 XRP pledged and not
  paid, shown apart. Progress, not escrow. [evidence/demo-v2-recordings.md; report.md §2]
- *The chain:* the teacher's own node is d9, drawn as Parent 2. Parent 1 (d8, dollars) and
  Parent 3 (d10, XRP) pay it 25 USD each at its front-door address, then the teacher's wallet pays
  the kindergarten (d6) 50 USD, with an approval "up to $55.55". Totals 50.00 and 50.00. The
  app does not link the two. [evidence/demo-v2-recordings.md]
- *D9/F2, Kidgarten's node stops:* killed eight seconds into a payment and down 4 min 1 s; the
  payment was stuck at 7.89 of 25.00 USD, then finished at exactly 25.00 USD, once.
  [evidence/demo-v2-recordings.md; evidence/s15dec-tests.md test 3]

**What was not shown, and why you must say so.**
- *No real money, no public network.* Everything is test XRP and a test dollar on a fake ledger.
  [report.md header]
- *The front door is not harmless.* It holds no key and cannot approve anything, but it reads the
  secret of every incoming payment. Dassie's own design text says an operator also on the payment's
  path could keep the payment for a client that does not check signatures. We did not run that; it
  is Dassie's text. [report.md §4; notes/front-doors.md]
- *A node restored from its phrase could not pay through its former peers.* One node, once, 13
  minutes: its identity and balances came back, but its former uplink's settlement was refused 90
  times and no payment went through. A hub withdrawal from the same node worked at once, so "cannot
  pay at all" is wrong. Which of two things keeps the room short is untested. Do not say a restored
  node can pay again. [report.md "Restoring a node from its phrase"; evidence/s15dec-issue4-proof.md]
- *Reminders are recorded, not sent.* The demo has no message channel. Never say one was sent.
  [report.md §7]
- *Most scenarios ran once.* Only D3 to D7 were repeated from clean networks. The demo script ran
  end to end twice from clean on 14 December. [report.md §3; demo-script.md]
- *One payment across currencies stops at about 49 dollars.* Each payment moves Kidgarten's
  price, and the quote leaves 1 % of room. The demo pays 25; never type more than 40. Several
  payments in a row are fine. [evidence/s18dec-cross-asset-size.md]

## The talk, with times (the 8-minute path)

Times are slots from [demo-script.md]; pace is about 150 words a minute. Words in square brackets
are what you do, not what you say. Press 2 at the start of D2 and D4.

**0:00 – 0:35 · Title and the question**

Dassie lets people run their own payment node: a small server that holds their own money. Our
question: can a school app collect money for a trip, and never hold it?

A school asks each family for 25 dollars. The app, Kidgarten, keeps the list. But each family pays
from its own node, and approves in its own wallet. We tried paying in dollars, paying from another
currency, and giving a family's home node an address others can pay. One laptop, test money, made-up families.

**0:35 – 0:45 · The network**

Three parents run their own nodes at home. They reach everyone, each other included, through
Kidgarten's node, which passes money on to the school. Two hubs, shared account books on a test ledger, let the nodes settle
up. Every box here runs Dassie; only the app, which you will see on the phone, is ours. The front door is how a parent with no public address can be paid by an ordinary wallet. It only relays; it holds nothing.

**About 10 seconds · What is real, and what is simulated** (the slide now comes right after the network; D2 starts at about 0:55, and the module skip times below stay as they are, which keeps a small margin)

One thing before we start, so you know what you are looking at. The network does the real work: it routes, converts, settles and signs. The app only keeps the list and the totals, and pretends to send reminders. We claim no real money and no public network. And later I will show why the front door is not harmless.

**0:45 – 2:05 · D2, the collection** [press 2, then Space]

We are about to watch family f02 pay their 25 dollars from their own node. This is a recording of a
real run. The school asked for 25 dollars. The list lives in the app. Now the app asks the school's
node for a payment request [step 1 of the call list]. And it asks the parent's node for a quote
[step 2]: about 25 dollars 25 cents, a small margin on top.

[At the wallet, pause.] This is the parent's own node, not the app. Notice the colours: a green
frame is a node's own screen, and blue is the app. Kidgarten cannot approve this. The parent does,
up to this amount. That permission is called a grant. [step 3]

Now the money moves. The parent's node sends tiny packets, ten cents at most, through Kidgarten's
node to the school's. Between neighbours, the nodes settle up over a hub. That takes about seventeen
seconds. [steps 4 and 5]

[Paid, pause.] The school's node says the money arrived. Only now does the app count the family.
Reminders are recorded, never sent. The point: the app keeps the list. The parent keeps the money.

**2:05 – 3:00 · D4, another currency** [press 2, then Space]

Another family. They hold XRP, but the school takes dollars. This is a recording too. Before
approving, the app shows the price: about 50.5 XRP for 25 dollars.

The parent's node pays in XRP. Kidgarten's node converts it to dollars as the packets cross. Two
hubs move, one for XRP, one for dollars. It cost about a quarter of a percent over the test rate,
with Kidgarten's node balanced. Open Payments is how you ask and approve. Underneath, Dassie nodes
route, convert and settle. This is that part.

What does not work: one 50 dollar payment across currencies failed. Each payment moves Kidgarten's
price, and past about 49 dollars it leaves the quote's room. Smaller payments, even many in a row,
go through.

**3:00 – 3:50 · D7, the front door**

A parent's address. A front door is a relay for nodes with no public address; it holds no key and no funds. The parents' nodes run at home with no public name. Kidgarten's front door gives
each one an address under its own domain, and passes requests through.

Every answer is signed by the parent's own node. So a door that rewrites an answer is caught, if the
client checks. We built a dishonest door. Our checker refused every forged answer. The Elixir Open
Payments SDK, the one client we ran, accepted them. Others should too, since the signature is
Dassie's own addition, but we did not run them.

The door has no key and cannot approve anything. But it is not harmless: it sees every incoming
payment's secret. Dassie's own design says an operator on the payment's path could keep payments
from clients that do not check. We did not run that. So the app should check signatures, and say
what Kidgarten can see.

**3:50 – 4:55 · Module 1, D10** (skip first; play only if the clock is at 3:50 or earlier)

What follows are recordings of earlier runs on the same network, played at double speed. A class
fundraiser. The class wants 1,000 XRP, a test coin. A parent pays a 20 XRP pledge from their own
node, through Kidgarten's node, to the association. The app counts only what arrived: 20 of 1,000.
Two percent, one contribution. The other 990 are promises. They are shown apart, never as progress.
It is progress, not escrow. The money went straight to the association's node. The app never holds it.

**4:55 – 5:55 · Module 2, the chain** (skip second; latest start 4:55)

Here the teacher has a node: the one marked Parent 2. First Parent 1 pays the teacher 25 dollars,
then Parent 3 pays 25 from XRP, each approving in their own wallet. Then the teacher's wallet pays
the kindergarten the 50 dollar deposit. To the network, those are two ordinary payments. The
teacher's wallet collects in one and pays in the other. 50 in, 50 out. But the app does not link
them. The 50 is typed in, and nothing checks it against what was collected. And a person who
collects and forwards other people's money is an open custody question. We do not answer it.

**5:55 – 7:20 · Module 3, D9/F2** (skip last; latest start 5:55)

What if Kidgarten's own node fails in the middle of a payment? We kill it eight seconds into the payment. [First
cut card.] The payment is stuck, not failed. Part has arrived, about 8 of the 25 dollars. The family
is not counted as paid. The rest is still in the parent's node. We leave out about three minutes
here. [Second card.] We restart the node by hand. It rejoins its peers. [End.] The payment finishes
by itself, at exactly 25 dollars, once. Honest note: the parent's screen only says it is waiting. It
does not say why. And new payments are refused while that node is down.

**7:20 – 8:00 · The result, then the criteria**

Did it work? Yes, with limits. A school app can collect across nodes the families own, and never
touch their money. What went wrong is on the page: one payment across currencies stops at about 49 dollars,
home nodes needed a patch, and Kidgarten's node is a single point of failure. The problems we hit are
part of the result: three issues filed on Dassie, a fourth ready. [About 25 seconds. Slide: the
result, with what went well, what went wrong, and the issues found. Sources: report.md sections 2, 3,
13 and "The answer in short".]

The last slide (five criteria) stays up for questions: where to look to check anything said. A
school app can collect without holding the money. The repository shows how, and where it still
breaks. [report.md section 9]

Spoken words, about 900, which is about six minutes at 150 words a minute; the recordings fill the
rest of the slots.

## Thirteen questions a judge may ask

**1. Why not just use Open Payments alone?**
Open Payments is how a payer asks for a payment and approves it; every Dassie node serves it. It
does not say how the money gets from one side to the other. In these runs Dassie nodes did that:
Kidgarten's node forwarded, converted XRP to dollars, and settled with its neighbours over hubs.
[report.md §1; evidence/s5-4-gate.md] Whether another provider could do the same without Dassie we
did not test.

**2. What is Dassie adding, then?**
Self-owned nodes that sign their own answers, peering between nodes, routing through a middle node,
conversion, and settlement over hubs. We saw each of those run. We did not see a swap between peers
or a market maker. [report.md §1 table; notes/capabilities.md]

**3. Who holds the money?**
The parent's money stays in the parent's node. Kidgarten's app holds no node key and none of the
funds; it holds grants that can spend within limits the parent approved in their own wallet. The
Kidgarten node holds only its own funds, plus a bounded credit to each neighbour. If Kidgarten
hosted a parent's node, that would be full custody in practice, so we did not build it. [report.md
"The answer in short" and §4] Whether anything here is regulated custody is a set of questions, not
answers. [notes/custody-questions.md]

**4. What if the Kidgarten node goes down?**
A payment in flight is stuck, not failed. In two runs it finished by itself at exactly 25.00 USD,
once, after the node came back, about five and a half minutes after it was killed. New payments are
refused at the quote while it is down. The node is the parents' only way out and the only converter,
so it is a single point of failure. [evidence/s15dec-tests.md test 3; evidence/demo-v2-recordings.md;
report.md §3] The parent's screen only says "waiting"; it does not say why.

**5. Is this real money?**
No. Test XRP and a test dollar on Dassie's fake XRP Ledger, made-up families, one laptop. Nothing ran
on a public testnet. [report.md header and §14]

**6. What did you find that is not working?**
A single payment across currencies stops at about 49 dollars: it moves Kidgarten's price further
than the quote allows. Smaller ones pass, several in a row too. A parent's node could not
pay as an Open Payments client at the pin; the demo uses a dev-only patch and a local forwarder, and
it is filed upstream. The front door's consent page never moved on in Safari; fixed in a patch and
filed upstream. A grant for the whole amount cannot pay the remainder after a partial payment. And a
replaced app finds the money but not whose it was. [report.md §3 and §13]

**7. What would you do next?**
*Inference*, not a plan: run it on Dassie's public testnet, with a second uplink so one node is not
a single point of failure; make the app check signatures; find out what keeps a restored node from
paying (we have a draft upstream issue, not yet filed); and put it in front of real users, which
this project could not do. [report.md §3, §13, §14]

**8. What is the front door, and why have one?**
A parent's node runs at home and has no public address, so an ordinary wallet cannot reach it. The
front door is a relay Kidgarten runs: it gives each parent an address under Kidgarten's domain and
passes Open Payments requests through to the parent's node. It is a Dassie mode of its own, not a
node: no ledger, no wallet, no key. The parent's node still signs every answer, and the node ID is in
the address, so a client that checks can tell if the door changed one. What it costs: the door reads
each request, including an incoming payment's secret. [notes/front-doors.md; evidence/s5-3-d7.md]

**9. Why is the front door not harmless?**
It holds no key and cannot approve anything, but it reads the secret of every incoming payment. A
door whose operator also runs a node on the payment's path could, by Dassie's own design text, keep
payments from clients that do not check the node's signature. We showed that the Elixir SDK, the one client we
ran, accepts forged answers and our verifier refuses them; other clients were not run. We did not run the keeping. [report.md §4;
evidence/s5-3-d7.md; notes/front-doors.md]

**10. What if a parent loses their node?**
We tried one restore, once. From its 20-word phrase alone, the node got its identity and balances
back, but its grants and payments were gone and it made no payment in 13 minutes through its old
peer; the peer's settlement was refused 90 times. A hub withdrawal worked at once. A restore from a
copy of the data made at stop brought everything back within a minute. So say: the money was not
lost, and the node can withdraw it, but it cannot pay through its old peers. [report.md "Restoring a node from its phrase";
evidence/s15dec-issue4-proof.md]

**11. What does a conversion cost?**
About a quarter of a percent over the test rate when Kidgarten's node is balanced, with default
charges: 50.130 XRP for 25 dollars. From an unbalanced start it was about 11 to 12 percent, which is
not what a conversion costs in general, it is what that bad start cost. Payments in a row cost a
little more each time, and one payment stops at about 49 dollars, where it has moved Kidgarten's price
past the quote's 1 % of room. [report.md §5; evidence/s18dec-cross-asset-size.md]

**12. How much of this is live, and how often did it run?**
Say it plainly: the scenes on the deck are recordings of real runs on this laptop; the front-door
checks are the one thing that can be typed live. The demo script ran end to end twice from clean on
14 December. D3 to D7 were repeated from clean networks; most others ran once. The reminders in the
app are recorded and never sent. [demo-script.md; report.md §3; evidence/s7-2-run-through.md]

**13. How was AI used, and what did it cost?**
Nearly forty Claude Code sessions wrote the code and notes; the owner set the questions and ran the
screens. The model was chosen by where a mistake would be silent. Each phase ended with an AI code
review and an adversarial gate, and the gates caught more than the sessions did. Spend: about
US$27 of usage credits by 14 December and 86 percent of one seat's weekly limit, both account-wide.
No per-session cost is reported by the tool. [report.md §10]
