# S6.2c — Final gate: code review, the custody and money claims, and the acceptance criteria

Date: 2026-12-14 · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` (`../dassie` at this commit,
clean) · **no network was run in this session.** Every claim was checked against the files it
cites, recorded logs, and Dassie's source read at the pin with `git show` and `git grep`. Run here:
the harness's tests, a syntax check of two scripts and of the view page's script, the fixture
validator, and `git apply --check` of one patch against the pin.

Labels as in `../CLAUDE.md`: *source*, *inference*, *runtime observation*. A runtime observation
here is a re-reading of a recorded log, named with its path.

Scope: the commits after `b2153c1` up to `2fef571` (S6.1's tools and evidence, the claim inventory,
the S6.2b gate's fixes and check file); the 22 custody and money-rule rows and the 4 flagged rows
of [`s6-2a-claims.md`](s6-2a-claims.md) and [`s6-2b-check.md`](s6-2b-check.md); the 17 acceptance
rows (`ACC-…` in the inventory).

## 1. `/code-review high`

Run first, at level **high**, on `git diff b2153c1..2fef571`: the harness changes the S6.2b gate
made (`network_view.ex`, `network_view_live.ex`, `payments.ex`, the feed), the recovery tools
`../harness/s6-1-recovery/`, `../patches/client-refusal-reason.patch`, and the notes and evidence
of S6.1, S6.2a and S6.2b. The recorded logs were read only where a finding needed them. Nine
findings:

| # | Finding | Severity | What became of it |
|---|---|---|---|
| R1 | `f6watch.sh` as committed could never see a quote: the school's port, `$((B+6))`, stood inside single quotes, so `quoteSend` was sent that text as the recipient. The recorded watch logs print `d8uplink` and `q8` where the committed script prints `d9uplink` and `q9`: the script was tidied after the runs it is cited for | important | **Fixed:** the recipient is built with the port expanded (checked: `zsh -n`, and the JSON the line builds parses with the recipient `https://d6.localhost:41006/pay/dsusd`). The folder's README now says the scripts were tidied after the recorded runs and what the old labels were. **Not run against a network.** The recorded times stand on their logs, not on this copy of the script |
| R2 | The live view could still skip events for good: `catchUp` applied the buffered events even when the log fetch failed, so the page moved past the gap and never fetched again (`network_view_live.ex`) | important | **Fixed:** the buffer is applied only after a fetch that succeeded; a failed one keeps it, and the next pushed event tries again. Checked: the page script parses (`node --check`), `mix compile --warnings-as-errors` clean, `mix test` 159 passed. **Not checked in a browser** against a running harness |
| R3 | A view page left open shows nothing after the harness restarts: a new run numbers its events from 1 and the page keeps the old run's last number | pre-existing | **Rejected as a code change** this late without a browser run; `../harness/orchestrator/README.md` now says to reload the page after a harness restart |
| R4 | `s6-1-f6.md` stated as fact what its own verdict table labels inference: "it still cannot use its old uplink", "it cannot move it over Interledger", the heading "Why it cannot pay" (`../CLAUDE.md`: "Three labels, never mixed") | nit | **Fixed**, see G2 below |
| R5 | `d9run.sh` went on to its "d5 down" payments when it found no process on d5's port | nit | **Fixed:** it stops with a message. Not run |
| R6 | `d9run.sh` listed the school's incoming payments without a limit; the node then lists the newest 100, as the folder's own README warns | nit | **Fixed:** `{"limit":1000}`. Not run |
| R7 | `respawn.ts` splits a saved `ps -E` line at upper-case names only, so a lower-case variable is glued to the value before it, and an argument with a space is split | nit | **Rejected as a code change** (the tool produced the recorded restarts, whose printed `DASSIE_` values are in the logs); the README now states the limit |
| R8 | The recorder notices a replaced feed file only when it is smaller than what it had read | nit | **Rejected:** each run is given a new feed file, as the feed's README says since S6.2b |
| R9 | `../notes/dassie-issue-drafts.md` ended the stored pull request text for issue 3 with a "Generated with Claude Code" line (`../CLAUDE.md`: AI use is recorded in the *As built* record) | nit | **Fixed:** the line is removed. The drafts were not filed, pushed or otherwise sent anywhere |

Read and found sound: `payments.ex` (`Store.transact/2` answers `:ok` for `apply_observation/2`,
so a listed observation is still written when applied); the recorder's shrink test; and
`client-refusal-reason.patch`, which applies to the pin alone (`git apply --check`) and whose
`refusal_reason` bounds and cleans the other wallet's text before it reaches an error. The patch's
tests were not run here.

Not escalated anew: **CR1** of the S6.2b gate (the feed can misname a payer's hop) stays open as it
was left, bounded as that gate recorded; it needs a network run.

## 2. The gate's own adversarial review

It did not rely on §1. It doubted the custody claims against Dassie's source, and the claims about
restoring a node against the one run there is.

| # | Finding | What became of it |
|---|---|---|
| G1 | **A front door operator is not harmless when it also runs a node on the path.** `../notes/keys-and-custody.md` said "none; cannot move anyone's funds". *Source:* a front door "terminates TLS, so it reads the requests and answers, including the STREAM secret of an incoming payment" (`spec/areas/http.md:52`), and "a front door whose operator also sits on the payment's path could fulfill the payment's packets itself and keep them" for a client that does not check the node's signature (`spec/designs/periphery.md:141`). The demo's Kidgarten runs both the front door and the core node every parent's payments pass through; *runtime observation,* a plain Open Payments client does not check signatures (`s5-3-d7.md`) | **Fixed** in `keys-and-custody.md` §5, `front-doors.md` and `custody-questions.md` (Q12): holds no funds and no node key, cannot spend what a node holds, but is in that position toward payments coming in to nodes behind its door. Not run here: it is *source*, from Dassie's own design text |
| G2 | **Restoring from the phrase: the claims said more than the run showed.** One node (d10, periphery) was restored once. Shown (*runtime observation,* `s6-1-logs/F6/`): the same node ID; the XRP Ledger account and the hub account reading 851.137642 and 95.936658 XRP as before; no grants, payments or holds; six payments refused at the quote; d5 logged `sequence=4 status=400` 17 + 44 + 29 = **90** times (`A-d5-about-restored-d10-excerpt.txt`); the peering ended `ShortOfRoom` twice. Not shown: that the node can spend or withdraw the balances it reads; a payment through a peer it never settled with; any restore of a core or hosted node. The cause is *inference* from `spec/areas/settlement.md:188-194` (a channel "outlives the peering", its sequence "never resets", the receiver "applies only the next sequence … and refuses anything else", a closed channel's "row stays on disk with its sequences"); the 400 answers give no reason | **Reworded:** `s6-1-f6.md` (verdict row "its identity and its balances", "Why it could not pay", the closing summary); `keys-and-custody.md` §3 gains the observation with what was and was not shown, and the by-role table no longer says the phrase lets the owner "continue elsewhere" without it; `capabilities.md` C1 and F6; `custody-questions.md` Q3 |
| G3 | The hub sponsor's escrow master key was "not assessed" after founding. *Source:* the sponsor "disables its master key last", and "the validators take an escrow only with the master key disabled, no regular key, … the signer list exactly the rules'" (`spec/areas/hubs.md:112`) | **Fixed** in `keys-and-custody.md` §5 and `custody-questions.md` Q8: on the escrow account the key signs nothing after founding; what else a sponsor can do to a running hub was not read |
| G4 | "A conversion costs 11–12 % over spot" read as the demo's cost | **Fixed** in `capabilities.md` C5, see RUN-5 in §3 |
| G5 | `capabilities.md` said the restarted node resumed "everything watched (16–72 s …)"; the payment left in flight completed at +109 s (`s6-1-f6.md`, part 1) | **Fixed** |
| G6 | `keys-and-custody.md` cites `spec/decisions/promotion-to-core.md` for "the hub answers for an account by its key" | **Checked:** the sentence is there (line 59). No change |
| G7 | Dassie's own backup page says a node set up again from its phrase has "the same XRP Ledger accounts, with what they hold" and "starts with empty books" (`apps/website/docs/node/backup/index.html`), and does not mention the old peers' settlement sequences | **Recorded,** not filed. S6.1 already names it a candidate upstream issue |

## 3. The custody and money-rule rows, and the four flagged rows

Each row of `s6-2a-claims.md` below was checked against the files it cites and, where it cites
Dassie, the pin. "Sources read" lists what was opened here.

| Row | Mark | Sources read at the pin, or logs | Note |
|---|---|---|---|
| OVR-2b | **supported as a question** (*inference*) | `../notes/custody-questions.md` Q11 | Dassie's source says nothing on regulation; the claim is a question and is posed as one |
| OVR-3 | **supported**, one wording to change | `spec/areas/settlement.md:86` ("Over a hub, the credit is the hold"); `spec/areas/connector.md:179` (two and a half largest packets) | the custody of a node run for someone else follows its **database**, not who holds the passphrase (OVR-7); a restatement that says "while holding its passphrase" understates it |
| OVR-7 | **supported** (*source*) | `crates/dassie-node/src/store/schema.rs:78-82` (`node_key.private_key`, 32 bytes, plain); `crates/dassie-identity/src/paths.rs:268-274` (`node/xrpl/<network>/account/<index>`); `crates/dassie-node/src/engine/core/schemes.rs:523-529` (the account is derived from the node key) | "full custody in practice" is *inference* from these; no hosted node was run |
| ROL-1, CUS-1 | **supported** (*inference*) | `keys-and-custody.md` §4; `spec/areas/payments.md` | the integrator holds grant tokens that spend within limits the owner approved: "no custody" is right, "nothing at all" is not |
| ROL-2, CUS-2 | **supported** (*inference* from source) | as OVR-3 and OVR-7 | |
| ROL-3, CUS-3 | **corrected** (G1) | `spec/areas/http.md:37,52`; `spec/designs/periphery.md:141` | no node key and no funds; reads STREAM secrets; could keep incoming payments of nodes behind it when it also sits on the path and the payer's client does not check signatures |
| ROL-4, CUS-4 | **supported as inference; the restore part reworded** (G2) | `spec/areas/rpc.md:23` ("Whoever can open the socket is the owner"); `spec/decisions/secrets-at-rest.md:9,11`; `schema.rs` as above | not built, not run. The claim "no arrangement at this revision avoids it" is *not found*, not proven absent |
| ROL-5, CUS-5 | **supported, sharpened** (G3) | `spec/areas/hubs.md:112,147`; `crates/dassie-hub/src/escrow/keys.rs:84-91`; `../notes/hubs.md:41-50` | the sponsor's 2 XRP by default is the escrow's reserve and fees, "not the hub's liquidity": it is not capital at risk in the members' money |
| ROL-6, CUS-6 | **supported**; citation added here | `crates/dassie-hub/src/escrow/keys.rs:22-29` (a validator's escrow key "signs the escrow's transactions, as an entry of its signer list"); `spec/areas/hubs.md:112` (each escrow key weight 1, quorum q) | the inventory had no citation for these two rows |
| ROL-7, CUS-7 | **supported, one word to change** | `crates/dassie-cli/src/market_maker/mod.rs:134` (`wallet_from_file(&config.passphrase_file, …)`); `spec/areas/rate-feed.md:105`; `s2-2-market-maker.md:4` | no market maker ran: "only the scenario was run, not `dassie market-maker`". "Observed" overstates; it is *source only*. "Market risk" is *inference* |
| CUS-8 | **supported** (*source*) | `schema.rs:100-105` (`sessions` has no user column); `spec/areas/payments.md:14` (one wallet address per asset) | |
| F3 | **supported** (*runtime observation*) | `s5-2-logs/f3-02-after-partial.txt`, `f3-03-after-second-read.txt` (received 4000000000, applied 4000000000, outstanding 6000000000, twice the same), `f3-05-final.txt` (10000000000, outstanding 0, `:paid`), `f3-calls-summary.txt` (one "does not accept that much") | ran once |
| F4 | **supported** (*runtime observation*) | `s4-3-logs/f4-reconcile-twice.txt` (`equal: true`) | ran once |
| ACC-5a | **supported** (*inference* from source) | `keys-and-custody.md` §5 after G1–G3 | |
| ACC-5b | **supported** | `custody-questions.md`: 17 questions, each with the fact it rests on, none answered as law | |
| RUN-5 | **fixed** (flagged by S6.2b) | `s2-3-gate.md` C5; `s5-1-d4-balanced.md:18-31`; `s5-4-gate.md` (D4 table) | three figures, each with its inventory and charges, all against the dev spot of 2 XRP per USD: about 11–12 % from spot with fee 0, the converter holding far more of one asset; **+0.26 %** from a balanced start with default charges (50.130 XRP for 25 USD); **+1.78 %** from a balanced start with a 1 % fee and 0.5 % spread on d5 (50.892 XRP). The +1.78 % includes the fee and spread; it is not the curve alone. `capabilities.md` C5 now says so |
| ACC-1d | **partly met** (flagged) | `s5-4-gate.md`; `s4-3-*.md`; `s6-1-*.md`; `s5-6-runs.md` | reproduced from clean networks: D3–D7. Once each: D1, D10, F1, F3, F4, F5, D8; D9 and F2 once per configuration; D2 once, plus one more payment of its collection on another network. `capabilities.md` now has the table |
| ACC-3e | **fixed** (flagged) | `s4-3-gate.md` (the table of the phase 4 gate) | its three last rows predate conversion and settlement runs; `capabilities.md` now carries a current section that replaces them and names their evidence |
| ACC-6 | **not met** (flagged) | — | no file in this repository holds the integration handoff; it is a later session's |

22 rows by scope and 4 flagged rows: all marked. None is left without a source or an evidence
file: the rows the inventory marked "no citation" (ROL-1 to ROL-4, ROL-6, ROL-7, CUS-6, OVR-2b)
have theirs in the table above.

## 4. The acceptance rows

IDs as in `s6-2a-claims.md`. **Met** means the evidence file shows it; the limit is stated where
there is one.

| ID | Criterion, in short | Mark | Evidence | What is short |
|---|---|---|---|---|
| ACC-1a | Dassie revision pinned and recorded | **met** | `../README.md` | |
| ACC-1b | local-network startup instructions | **met** | `../notes/running-the-dev-network.md`, `../notes/demo-network.md` | later sessions started new networks from them (three at the phase 5 gate); nobody outside the project has |
| ACC-1c | synthetic fixtures, with schema and validator | **met** | `../fixtures/` | run here: "all fixtures valid (8 files, 87 obligations, 7 wallets)" |
| ACC-1d | traces and flows, reproducible | **partly met** | `s5-4-gate.md` and the files in §3 | D3–D7 reproduced from clean networks; the rest ran once |
| ACC-2a | routing evidence, labelled | **met** | `s5-4-gate.md`, `s5-1-d5.md` | one path per destination: fee weighting of a choice is source only |
| ACC-2b | conversion evidence, labelled | **met** | `s5-1-d4-balanced.md`, `s5-4-gate.md` | 25 USD pays; a single 50 USD payment fails |
| ACC-2c | liquidity evidence, labelled | **partly met** | `s5-1-d4-balanced.md`, `s5-1-f5.md` | a node refilling its hub and a drained node were seen; swaps between peers and a market maker never ran |
| ACC-2d | settlement evidence, labelled | **met** | `s5-2-d6.md`, `s5-4-gate.md` | on Dassie's fake XRP Ledger; the escrow's guarantees are source only |
| ACC-3a | demo of a direct payment | **met** | `s4-3-d1.md` | ran once |
| ACC-3b | demo of a multi-participant group collection | **met** | `s4-3-d2.md`, `s6-1-d8.md` | at most three of the twenty families paid on one network; the others are fixtures, as designed |
| ACC-3c | demo of split obligations | **met** | `s5-2-d3.md`, `s5-4-gate.md` | |
| ACC-3d | demo of a target-based fundraiser | **met** | `s4-3-d10.md` | ran once; one pledge of 20 XRP toward 1,000 XRP |
| ACC-3e | says which features the application simulates and which the network performs | **met in the written record** | `../notes/capabilities.md` (last section), `s4-3-gate.md` | whether the demo, when shown, says it is for the session that shows it |
| ACC-4 | the failure cases F1–F6 | **met** | `s4-3-f1-f4.md`, `s6-1-d9-f2.md`, `s5-2-f3.md`, `s5-1-f5.md`, `s6-1-f6.md` | each ran once; in F2 one cell (d9's new payment on network A) was not run; F6's restore is one node, once |
| ACC-5a | findings on custody and key control, by role | **met** | `../notes/keys-and-custody.md`, `../notes/keys-inventory.md` | from source; no hosted node, validator or sponsor of our own was run |
| ACC-5b | security and regulatory questions, as questions | **met** | `../notes/custody-questions.md` | |
| ACC-6 | a concise integration handoff | **not met** | none | not written yet; a later session's |

Of the 17: **met 14** (ACC-1a, 1b, 1c, 2a, 2b, 2d, 3a, 3b, 3c, 3d, 3e, 4, 5a, 5b; ACC-3e in the
written record only), **partly met 2** (ACC-1d, ACC-2c), **not met 1** (ACC-6).

## 5. What is not met or not shown, plainly

- **No integration handoff exists** (ACC-6).
- **Most scenarios ran once.** Only D3–D7 were repeated from clean networks.
- **No swap and no market maker ran;** the escrow's guarantees, promotion to core, names under a
  front door and fee weighting of a route are source only.
- **A single payment of 50 USD across assets fails** on the demo network; 25 USD pays.
- **A node restored from its phrase made no payment** in the one try; that it can spend the
  balances it reads again was not tried either.
- **Every custody finding is from source.** No node was hosted for anyone, and the front door's
  ability to keep an incoming payment (G1) is Dassie's own design text, not something run here.
- **Everything ran on a local network** with test assets on Dassie's fake XRP Ledger; nothing ran
  on the public testnet.
- **Not checked in a browser:** the two fixes to the live view page (S6.2b's and R2). **Not run
  against a network:** the tidied `f6watch.sh` and `d9run.sh`; the feed's hop naming (CR1).
