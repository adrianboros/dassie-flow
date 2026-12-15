# Custody and regulatory questions

Dassie revision: `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5`.

Questions for the project's report, raised by [`keys-and-custody.md`](keys-and-custody.md).
They are questions, not legal conclusions: nobody here is giving legal advice, and the answers
depend on the jurisdiction and on who the operator is. Each question names the fact it rests on,
with its label.

## Custody

- **Q1.** If an organisation runs a Dassie node for another party, is it the custodian of that
  party's funds? *Source:* the node's database holds the node key, which derives every spending
  key (`keys-and-custody.md` §1). The passphrase staying with the owner does not change what the
  host can do (§2, §3).
- **Q2.** Does it matter, for custody, that the host could also *obtain* the owner's passphrase
  through the wallet page it serves, as opposed to merely holding the node key? *Source:* the
  wallet is served by the node; an independent frontend is future work (§1).
- **Q3.** What does an owner of a hosted node actually keep by keeping the phrase: the right to
  continue elsewhere, the same identity's second node, or nothing the host lacks? *Inference,* §3.
  *Runtime observation* (one restore of one periphery node on a dev network,
  `../evidence/s6-1-f6.md`): the identity and the balances came back; no payment was made in 13
  minutes through the uplink it had before, and spending the balances was not tried.
- **Q4.** Is there any operating arrangement at this revision in which a host runs a node and
  does not hold its spending key? *Not found* in the spec and code read (§5). What would it take
  (a remote signer, a split key, an encrypted key with an owner-held secret) and would Dassie's
  decisions allow it?
- **Q5.** When a node holds funds of its own and also carries others' payments as a core node, how
  are the two separated in its books, and does the separation matter to anyone outside the node?
  *Source:* one pool of owner funds per ledger; peers' money is in holds and in flight, bounded
  (`settlement.md`, `connector.md` notes).
- **Q6.** Who is responsible when a node restored from the phrase and the host's copy of the same
  node both run, and both spend? *Inference,* §3.
- **Q7.** A hub validator holds one of 3f + 1 signatures over escrowed money that is not its own.
  Is a signing share custody, control, or neither? *Source:* rows 12–14; 3 of 4 signatures move
  escrowed money (`hubs.md` notes).
- **Q8.** A hub sponsor holds the escrow master key. What can that key do after founding, and is
  that custody of the members' money? *Source:* row 15; the sponsor's setup disables the escrow's
  master key last and validators take an escrow only with it disabled (`spec/areas/hubs.md`,
  "Setup and check"), so on the escrow account it signs nothing after founding. What else a
  sponsor can do to a running hub is not assessed here.

## Delegation, not custody

- **Q9.** A GNAP grant lets a third-party app spend from an owner's balance within limits. Is
  the app, or the operator of the app, anything to a regulator while it holds such grants for many
  owners? *Source:* `keys-and-custody.md` §4.
- **Q10.** If a wallet belongs to an organisation and several people act for it through grants
  or BTP tokens, who is the owner for the purposes of consent, records and disputes? *Source:*
  one owner per node, delegation by grant and token (§4).

## Operating a node and front door

- **Q11.** Does forwarding payments as a core node, with fees that default to zero but can be
  set, make the operator a payment service provider or money transmitter? *Source:* fees and
  spread are owner-set; credit is extended to peers from the node's own hold (`connector.md`,
  `settlement.md` notes).
- **Q12.** Does running a front door, which holds no node key but passes every Open Payments
  request on and sees the STREAM secrets of payments in flight, carry any obligation over the
  payments it relays or the names it gives out? *Source:* `front-doors.md`; row 27. And when the
  same operator also runs a core node on the payments' path: Dassie's design says such an operator
  "could fulfill the payment's packets itself and keep them" when the paying client does not check
  the node's signature (`spec/designs/periphery.md` §7). Is an operator in that position holding
  the payees' incoming money in any sense that matters, although it holds no key of theirs?
- **Q13.** Does a wallet address under the front door's domain, which moves with the front door
  operator, give that operator a role in the identity of the organisations behind it?
  *Source:* `payments.md` "The node's names"; `front-doors.md`.

## Records and recovery

- **Q14.** What records must an operator keep of a hosted node's transactions, and does the
  node's own journal and event log meet that? *Source:* books and an optional event log in the
  data directory (inventory B2, B4).
- **Q15.** If a host loses the data directory and the owner never kept the phrase, the funds on
  the ledger and in hubs are gone. Whose loss is that? *Source:* the phrase is "the owner's only
  backup" (inventory, Table 3).
- **Q16.** There is no revocation or rotation of a node's key. After a suspected compromise the
  only remedy is a new node and moving the funds. Who may decide that for a hosted organisation's
  node, and who pays the ledger and hub fees of moving? *Not found* (rotation); *inference* (§2).

- **Q18.** When a person (a parent, a teacher) receives others' contributions on a node they own and
  forwards them, are they holding funds for others in any sense that matters, and does the answer
  depend on the amount, the time held, or who asked them to collect? Q1 to Q17 concern hosts and
  hubs, not a person who is both a payer and a collector on one wallet. *Inference* (no run
  or source answers it); added 15 Dec 2026 from the scenario note's N1, as an open question only.

## Real money

- **Q17.** Everything above is about the test realm, which runs test XRP and a test stablecoin.
  The live realm is refused until Dassie's own conditions hold (`node.md` "Configuration"). Which
  of these questions change their weight, and which gain a regulator, when the realm is live?
