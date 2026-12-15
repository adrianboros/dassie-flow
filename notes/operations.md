# Operations: monitoring, failure and recovery

What an operator of the demo network sees and does when a node, the app or the front door goes
away, from the runs of S6.1 on `kidgarten-demo` (Dassie `610efe75` with `../patches/`). Labels:
**source** (Dassie at that revision, paths relative to its repository), **inference**, **runtime
observation** (with the evidence file). Everything here is a dev network with test assets.

## Monitoring that exists, as seen

| Where | What it showed | Label |
|---|---|---|
| The dev server's log | `error d5 exited with 137` when the Kidgarten node was killed; `error dN exited with 0` when a node was stopped on purpose. Both mark the node *failed*; the dev server never starts it again | runtime observation (`../evidence/s6-1-logs/D9/dev-server-excerpt.txt`); source `apps/dev/src/environment.ts` |
| A periphery parent's `dassie status` | `Uplinks  none yet, so no payment reaches the node …` while its uplink is down; `Relay … connected` throughout; with two pinned uplinks, only the live one listed | runtime observation (`../evidence/s6-1-d9-f2.md`) |
| A core node's `dassie status` (the school) | `peers: 0`, yet `listed by 1 of 1 bootstrap nodes` while its only bootstrap node (d5) was down: the second figure is its last view | runtime observation; *inference* for "last view" |
| A payment's own state (owner RPC `listOutgoingPayments`, the wallet) | `sending` with the amount sent so far, for as long as a route is missing; never `failed` within 6.5 minutes; then `completed` | runtime observation (`s6-1-d9-f2.md`) |
| The receiver's incoming payment | received so far, `paidInFull false`, matching the payer's figure | runtime observation |
| A new payment's quote | refused at once: "there is no route to the recipient" (routes already withdrawn) or after about 11 s "the rate to the receiver could not be measured" (routes still listed) | runtime observation |
| `dassie hub status` | the node's hub account, holds paying and taking, per peer | runtime observation (`s6-1-f6.md`) |
| The harness | nothing about the network; after a restart it shows received money as unmatched only after a reconcile | runtime observation (`s6-1-d8.md`) |

**Not there (runtime observation):** no alert or notification of any kind in the dev environment;
nothing tells the payer's app that the uplink is down except a failing quote. **Inference:** an
operator of the Kidgarten node would watch the process (a process manager restart), `dassie status`
of the core node, and payments stuck in `sending`.

## Recovery steps that worked

### The Kidgarten node (or any core node) died

1. Start it again **with the same settings on its own data directory** (on the dev network:
   the same command and environment, `../harness/s6-1-recovery/respawn.ts`; in production, the
   process manager).
2. Nothing else. Its peers, the parents' uplinks, routes, quotes and any payment left in flight came
   back by themselves: under 5 s after a 43 s outage, 16–72 s after a 4.5-minute outage, and a stuck
   payment finished 109 s after the restart at exactly its amount (runtime observation,
   `../evidence/s6-1-f6.md`).

### The app (harness) died or was replaced mid-collection

1. Start it again with the same configuration (fixtures, client key). Its store is in memory, so
   it starts empty (source: `../harness/orchestrator/README.md`).
2. Reconcile each collection: it lists the collector wallets and finds every incoming payment, made
   before the stop or while no app ran, as **unmatched receipts** (received, not applied).
3. **Match each receipt to its family by hand.** No screen offers it; it was done from a shell
   (`Orchestrator.Payments.match_receipt/5`, with a `Date`). Then reconcile again and check the
   totals (runtime observation, `../evidence/s6-1-d8.md`).
4. The consent requests the old app had sent stay pending in the payers' wallets until they lapse;
   a payer who approves one gets no payment from the new app. Ask the payer again from the new app.

### The front door's domain changed

1. Start the front door with the new domain and a certificate for it (same key, so the parents'
   relay setting holds), and restart each parent's node with its new name in `DASSIE_PUBLIC_NAMES`,
   on its own data. Point port 443 (or DNS) at it. On the dev network this took 16 s.
2. Grants, tokens, incoming payments and money on the parents' nodes all survive, under the new
   names, at the same paths.
3. **Hand every party the new addresses**: the app's wallets of record, payers' saved incoming
   payments, every client's continuation URIs. Nothing answers under the old domain (runtime
   observation, `s6-1-d8.md`).

### An owner lost a node's data (restore from the phrase)

1. Start a fresh node with the same settings; run `dassie setup --passphrase-file <phrase>`.
2. Give it the network's configuration again: its XRP Ledger account's config and each hub's config
   (`--asset`, `--scheme`). On the dev network these come from the dev environment and the hub's
   sponsor (`listHubFoundings`); on the testnet `dassie setup` adds the default hub itself
   (source: `keys-inventory.md`, R1).
3. Its node ID, its ledger account and its hub account with their balances come back.
4. **It could not pay over Interledger through its former peers**: each re-sent a settlement from
   the old peering (d10's uplink sequence 4; d6 sequence 8 and d7 sequence 2 in the later run), the
   restored node refused it each time (*source*, `crates/dassie-peer/src/node/settle.rs:481-488`;
   *runtime observation*, `s6-1-f6.md` and `s15dec-issue4-proof.md`), and the peerings ended for want
   of room. The refused settlement is not shown to be why the room is short (*source:* over a hub it
   books nothing). It could still **withdraw from the hub to its ledger account** (5 XRP, at once). No step
   was found that clears the refusals. Restoring from a copy of the data made when the node stopped
   (R2) brought everything back within a minute (*runtime observation*).

## What is lost, per failure (runtime observation)

| Failure | Lost |
|---|---|
| Core node killed and started again on its data | nothing |
| App killed and started again | its attempts and sessions; the link from each receipt to its family until matched by hand; pending consents |
| Front door domain changed | every old URL anyone holds; nothing on the nodes |
| Node data lost, restored from phrase | grants, incoming and outgoing payments, hub holds, the certificate, its ledger and hub configuration until given again, and the use of every former peer for payments over Interledger (*runtime observation:* d5's former peers d6 and d7; the refusal is *source*) |

## The single point of failure in the demo (inference from the runs)

The Kidgarten node is the only uplink of every parent and the only converter. While it is down, a
parent with one uplink can make no payment at all; a parent whose second uplink is the payee can
still pay that payee in its own asset; no one can pay across assets. A parent's wallet address keeps
answering through the front door meanwhile, so a payer's app can still read it and only fails at the
quote.
