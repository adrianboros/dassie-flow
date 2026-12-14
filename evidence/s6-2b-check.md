# S6.2b — Claim check, code review, and the network view against its logs

Date: 2026-12-14 · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` (`../dassie` at this commit,
clean) · **no network was run in this session**: every claim below was checked against files,
recorded logs and Dassie's source. The harness's tests and the view's tests were run.

Labels as in `../CLAUDE.md`: *source*, *inference*, *runtime observation*. A runtime observation
here is a re-reading of a recorded log or a replay of one, named with its path.

Scope: the uncommitted work of S5.6 (network view), S6.1 (independence, failure, recovery) and
S6.2a (claim inventory), which is everything changed since the S5.4 gate's commits; and the 83
rows of [`s6-2a-claims.md`](s6-2a-claims.md).

## 1. `/code-review high`

Run first, at level **high**, on the working-tree diff against `3b37bda` (the S5.4 gate's last
commit) and the untracked S5.6 and S6.1 files: the harness changes (`network_view.ex`, its
controller and LiveView, the hooks in `payments.ex` and `flow.ex`, the config and endpoint), the
component `../network-view/`, the feed `../harness/network-view-feed/`, the recovery tools
`../harness/s6-1-recovery/` and `../patches/client-refusal-reason.patch`. Seven findings:

| # | Finding | Severity | What became of it |
|---|---|---|---|
| CR1 | The feed names a hop's far node by joining the packet's execution condition across nodes' packet streams. Every hop of one packet carries the same condition and the streams arrive in no fixed order, so a payer's peering can be joined to the node two hops away (the payee) and stay misnamed for the run (`feed.ts`, `outgoing`/`incoming`) | important | **Escalated, not fixed.** A fix (an idea, not checked against Dassie: telling the next hop from later ones by a field each hop changes, such as the Prepare's expiry) needs a network run to verify, which this session did not make. Bounded meanwhile (*inference* from the code): in the demo topology a misnamed payer peering yields a hop payer → payee, which has no line, so it is listed as `hop.unplaced` and never drawn on a wrong line; a misnamed hop of d5 cannot occur (its only other receiver of the condition is itself, which the join skips). *Runtime observation:* both recorded logs have 0 unplaced hops (`replay_check.mjs`), so neither is affected |
| CR2 | The live page fetched the log before its socket subscribed, so events written between the two (and during a reconnect) were never shown | important | **Fixed** (`network_view_live.ex`): a pushed event that leaves a gap in `seq` makes the page fetch the log again before applying it. Checked: the page script parses (`node --check`) and the harness tests pass; *not checked* in a browser against a running harness (no network run) |
| CR3 | A listed incoming payment was written to the view even when the harness failed to apply it (`payments.ex`, `list_and_apply`) | nit | **Fixed**: written only when the store applied it, as the single read already did |
| CR4 | `feed.ts` declared a DSUSD scale "read from its status below" that nothing set | nit | **Fixed**: removed; the scale of 6 is now cited as *source* (Dassie `proto/dassie/owner/v1/hub_member.proto`: hub event amounts are "at six decimals: drops of XRP, or millionths of a token") |
| CR5 | The recorder's feed tail started from byte 0 and stalled for good if a feed file shrank | nit | **Fixed** for the shrink (read again from the start; new test "a feed file that shrank is read again from its start"); reading from byte 0 kept, and the feed's README now says to give each run a new feed file |
| CR6 | The XRP Ledger watcher reads the nodes' accounts once, at start | nit | **Rejected as a code change:** the feed is started after the network (as S5.6 did; accounts resolved for d5–d10); the README now says so |
| CR7 | `client-refusal-reason.patch` carried an AI co-author trailer; `../CLAUDE.md`: "No AI co-author trailers" | nit | **Fixed**: the trailer line removed from the patch header; the patch still applies with `git am` |

After the fixes: `mix format --check-formatted` clean, `mix compile --warnings-as-errors` clean,
`mix test` **159 passed** (31 properties, 128 tests; 158 before the new test);
`node --test network-view/test/` **8 passed**.

## 2. The gate's own adversarial review

It did not rely on §1. It re-read the S5.6 and S6.1 evidence against their logs and Dassie's source.

| # | Finding | What became of it |
|---|---|---|
| G1 | `s6-1-d9-f2.md`'s verdict table said d9's new payment on network A was refused "as d8"; there is no log of it (`s6-1-logs/D9/` has no `A1-…-new-d9` file, and `A1-one-uplink.txt` runs no d9 step) | **Downgraded** in the file: not run on A; *inference* that it would be refused as d8's was |
| G2 | `s6-1-f6.md` answered "Can it pay again?" with "No", and put "the restored node … expects sequence 1" under a *source* bullet. The log shows 90 refusals of sequence 4 with status 400 in 13 minutes and no payment; the 400s do not say why | **Reworded:** "not through the uplink it had before, in 13 minutes" (runtime observation); never again, and the cause, are *inference* from the spec's rule that settlement sequences never reset (`spec/areas/settlement.md`, settlement channels, which says what S6.1 quoted). Counts checked: 17 + 44 + 29 = 90 refusals, all `sequence=4 status=400` (`s6-1-logs/F6/A-d5-about-restored-d10-excerpt.txt`) |
| G3 | `../notes/operations.md` listed "settings" and "the use of its former peers" as lost on a restore, under *runtime observation*; one former peer was tried, and the settings were given again unchanged | **Fixed:** "its ledger and hub configuration until given again, and the use of its former uplink d5 (the one former peer tried; *inference:* any former peer it settled with)"; the cause line labelled *inference* |
| G4 | `../notes/capabilities.md` said D8 and D9 were not run, and that no passphrase was ever restored | **Fixed** from the S6.1 evidence: D8 and D9 rows (D9's verdict as *inference*, as its evidence labels it), a table for F2 and F6, and C1's "not shown" now records the phrase restore of d10 |
| G5 | `../notes/network-view-events.md` gave a hub move's time as "the feed's receive time", and the ledger's close time for `xrpl` lines | **Fixed:** moves carry the node's `observed_at_unix_ms` (*source:* `hub_member.proto`, `HubEvent`; the feed reads it); every recorded `xrpl` line has `t: null`; the six-decimal hub scale is now *source* |
| G6 | `s5-6-runs.md` said the view "shows each" of D4's eight ledger transactions in the settlement panel; the panel keeps its last 40 lines, so at the end three of the eight are in it | **Reworded** ("as it arrives"; all eight stay in the log) |
| G7 | The two recorded runs are labelled "D2 group collection, live" and "D4 cross-asset 25 USD, live", so a replay's banner reads "REPLAY OF A RECORDED RUN · not live · D4 …, live" | **Left** in the logs (they are evidence); a later run should not put "live" in `ORCH_NV_RUN` |
| G8 | `../notes/dassie-issue-drafts.md` (issues 2 and 3, and the pull request text for 3) ends with a "Generated with Claude Code" line and calls itself "ready for the owner's review; to file after the demo" | **Left unchanged and unfiled.** Nothing was filed, pushed or amended upstream. Whether a draft keeps that line is the owner's call when filing |
| G9 | S6.1's finding that a node restored from its phrase alone cannot settle with its former uplink is labelled correctly in `s6-1-f6.md` after G2 (observation for what happened, inference for the cause and for "any former peer"), and is "recorded here, not filed" | **Checked**; no issue draft was added for it, and none filed |

## 3. S5.6 reviewed against its recorded event logs

Logs: [`s5-6-logs/d2-run.jsonl`](s5-6-logs/d2-run.jsonl) (876 events) and
[`s5-6-logs/d4-run.jsonl`](s5-6-logs/d4-run.jsonl) (1426 events). Counts by `jq` over the logs.

| Element the view animates | Its source in the log | Checked (runtime observation) |
|---|---|---|
| Hops: a dot along a line, a count beside it | `hop` lines, `src: hops`, each with `basis` | D2: d9→d5 406, d5→d6 337; D4: d10→d5 684, d5→d6 525; the replayed page's line counts are the same (`406@d5|d9`, `337@d5|d6`). Every hop line has `basis`; 0 hop lines carry an amount or asset; the packet dot has no text in the page (0 labelled packets) |
| Amounts and conversion: the quote, the payer's payment, the receiver's incoming payment, the collection total | `quote`, `payment.status`, `incoming.observed` (`src: adapter`), `totals` (`src: harness`) | D4 page: "d10 → d6: pays 50.509192259 XRP for 25.00 USD delivered #0004", "d10: sent, sent 50.124292205 XRP (receiver gets 25.00 USD) #1424", "d6: completed, received 25.00 USD of 25.00 USD #1422", trip 25.00 USD received #1423; each equals its log line. D2: quote 25.252525253 USD for 25.00 USD (`seq` 4), sent 25.00 USD (`seq` 875), trip 25.00 (`seq` 874) |
| Settlement and the XRP Ledger: a panel line and lit `settles`/`ledger` lines | `hub.op`, `hub.move` (`src: hub`), `xrpl.tx` (`src: xrpl`) | D2: DSUSD hub 81 `hold-fund` (d5 38, d9 43), 2 `withdraw` (d6); 2 ledger payments 10.29967 and 12.39963 to d6. D4: XRP hub 83 `hold-fund` (d10), 4 `withdraw` (d5); DSUSD hub 39 `hold-fund` (d5), 2 `withdraw` (d6); 8 ledger payments, all `tesSUCCESS`: d10's deposit 53.357692 XRP, d5's withdrawals 11.299440, 11.799350, 11.199330, 11.799190 XRP, d5's DSUSD deposit 16.745057, d6's withdrawals 11.848079 and 11.578282. All as `s5-6-runs.md` states |
| Captions | `caption` lines, `src: caption`, `explains: true` | One per log (`seq` 3), drawn under "Explanation, not an observation." |
| Nodes and lines | the `topology` line (`seq` 2) | 10 nodes, the lines the recorder's `topology/0` lists |

**Replay from the static page with the harness stopped** (runtime observation): the repository
served by a plain file server on loopback, no harness, feed or dev network running, the page
`network-view/index.html?log=…&speed=0`. It ended on **`d8d86106`** for D2 and **`651a3833`** for
D4, the digests `s5-6-runs.md` records and `replay_check.mjs` prints in Node. Every element marked
`data-nv` (273 in D2, 356 in D4) carries the `seq` of an event in the log; none without one.

**No amount on a packet** (*source*, this repository): `draw_hop` in `network-view.js` makes a
circle with no text; the hop line kind has only `from`, `to` and `basis`; the feed writes nothing
else for a hop (`feed.ts`, `emitHop`).

Not covered: a replay of a simulation seed's run (S5.6 recorded none); a live page after the CR2
fix; a route longer than two hops (none occurred).

## 4. S6.1's evidence reviewed the same way

| Evidence | Checked against | Result |
|---|---|---|
| D8 (`s6-1-d8.md`) | its verdict table against the time table and `s6-1-logs/D8/` | supported; the claims about what survived the domain move each name their log in `move/` |
| D9 and F2 (`s6-1-d9-f2.md`) | `s6-1-logs/D9/`: the in-flight payment held `sending sent 5900000000` from 10 s to 240 s (`A1-one-uplink.txt`); new payments on A refused "there is no route to the recipient" (3 lines); on B two refused "could not be measured"; the school's incoming payments on B all `paidInFull true` | supported, except d9 on A (G1, downgraded) |
| F6 (`s6-1-f6.md`) | `s6-1-logs/F6/`: the 90 refusals of sequence 4; the spec lines it quotes (`spec/areas/settlement.md`, lines on channels outliving a peering, sequences that never reset, the receiver refusing anything but the next) exist at the pin | supported after G2. The verdict's "16–57 s … 54–72 s … 97 s" match its table; the stuck payment completed at +109 s |
| Sim seeds (`s6-1-sim-seeds.md`) | `s6-1-logs/sim/seeds-summary.txt` and the run logs listed | supported as recorded; **not re-run** here (a sim build was not worth the usage cap); each seed is recorded with the commit it replays at |
| `../notes/operations.md` | the three evidence files | supported after G3 |

## 5. The claim rows

Rows of [`s6-2a-claims.md`](s6-2a-claims.md), by ID. **To S6.2c by scope** (custody and the money
rules, not judged here): OVR-2b, OVR-3, OVR-7, ROL-1 to ROL-7, CUS-1 to CUS-8, F3, F4, ACC-5a,
ACC-5b (22 rows). The other **61 rows** are marked here.

| Mark | Rows |
|---|---|
| **supported** | CAP-1, CAP-2, CAP-2b, CAP-3, CAP-4, CAP-5, CAP-6, CAP-7, CAP-7b, CAP-8, CAP-9, CAP-9b, CAP-10, CAP-10b, CAP-11, CAP-11b; RUN-2, RUN-3, RUN-4, RUN-6, RUN-7, RUN-8, RUN-9, RUN-10, RUN-11; OVR-1, OVR-2, OVR-4, OVR-5, OVR-6; D1, D2, D3, D4, D5, D6, D7, D8, D10; F1, F2, F5; ACC-1a, ACC-1b, ACC-1c, ACC-2a, ACC-2b, ACC-2c, ACC-2d, ACC-3a, ACC-3b, ACC-3c, ACC-3d, ACC-4 (54) |
| **downgraded or reworded** (the note fixed) | RUN-1, D9, F6 (3) |
| **flagged for S6.2c** | RUN-5, ACC-1d, ACC-3e, ACC-6 (4) |

54 + 3 + 4 = 61: every row outside custody and the money rules has a mark. Where a mark needs a
reason or a citation the inventory lacked:

| Row | Mark | Why |
|---|---|---|
| CAP-4 | supported | `MAX_FIRST_HOPS = 4` (*source:* `crates/dassie-peer/src/routing.rs:23`); converting packets count toward no hop (`spec/areas/connector.md:200`) |
| CAP-6 | supported | "only rates learned at most an hour before `now`" (`spec/areas/connector.md:82`) |
| CAP-7b | supported | label fits once the Dassie line is cited: `spec/designs/settlement-hubs.md:123` (fault model); `notes/hubs.md:85` carries its own source for resets |
| CAP-10b | supported | every figure has a Dassie constant: client incoming payment ≤ 7 days, default 24 h (`crates/dassie-node/src/engine/core/incoming.rs:100-102`); quote 5 min (`open_payments/spending.rs:28`, `QUOTE_LIFETIME_MS`); token 1 h (`open_payments/auth.rs:36`); pending grant 10 min (`auth.rs:38`); outgoing deadline 10 min (`engine/core/payers.rs:41`) |
| OVR-2 | supported | `spec/areas/connector.md:50` and `:200` (a converting packet's fee weighs no hop) and `notes/connector.md:68` (the FX net can be negative) |
| RUN-1 | **downgraded** | "no passphrase was used" was true at the phase 2 gate; S6.1 restored d10 from its phrase (`s6-1-f6.md`, part 2). `../notes/capabilities.md` C1 updated |
| RUN-11 | supported | `s5-4-logs/A/d4-25.txt:131`, "506 packets … last-hop out 25000000000" |
| D8 | supported (note fixed) | `s6-1-d8.md` supports the claim as written; `../notes/capabilities.md` no longer says "not run yet" |
| D9 | **downgraded** (stays *inference*; note fixed) | the verdict is labelled inference in its evidence and now in `capabilities.md`; one of its six cells (d9 on A) had no run and is now inference too (G1) |
| F6 | **reworded** | the recovery figures stand; "16–72 s" leaves out the stuck payment, which completed at +109 s; the restore's "could not pay" is a 13-minute observation, its cause and permanence inference (G2) |
| ACC-1b | supported as *inference* | the steps exist (`notes/running-the-dev-network.md`); that a reader can follow them cold was not run |
| RUN-5 | **flagged** | "about 11–12 % over spot with fee 0" holds for the early, unbalanced runs (`s2-3-gate.md` C5); from a balanced start D4 paid **+1.78 % over spot** (`s5-1-d4-balanced.md:31`). A reader would take 11–12 % as the demo's cost; the final table should give both and say which inventory each had |
| ACC-1d | **flagged** (thin) | D3–D7 were reproduced twice from clean networks (`s5-4-gate.md`); D1, D2 and D10 ran once each at the phase 4 gate, D8 and D9 once each in S6.1. "Reproduced" fits part of the set: partly met at most |
| ACC-3e | **flagged** (evidence stale) | the cited table (`s4-3-gate.md`, simulated vs. network features) was written before conversion and settlement were exercised, and says they were not; `../notes/capabilities.md` is now the current statement. S6.2c should cite that, or have the table brought up to date |
| ACC-6 | **flagged** | no file holds the integration handoff yet (it is a later session's) |

## 6. What was not run, and why

- **No network run.** The owner's usage note asked for none unless a claim could not be checked
  otherwise; every claim here could be, from recorded logs and source.
- **CR1's fix** (the hop join): needs a network run to show the fix names hops right.
- **CR2's fix in a browser** against a running harness: same reason; covered by syntax check and
  the harness tests only.
- **The simulation seeds** were not re-run (a `dassie-sim` build and runs for a check S6.1 already
  recorded with its commit and trace digests).
- **Single runs** stay single: D8 (network A), D9/F2 (one run per configuration), the restore from
  a phrase (once, d10), d9's new payment on A (not run at all, G1).
- **Not tried by anyone:** a graceful stop of d5 as D9; restoring a node from a data copy (R2);
  names under a front door; promotion to core; swaps and a market maker; the escrow's guarantees;
  fee weighting of a next-hop choice; a network-view replay of a simulation.

## 7. Rows for S6.2c

By scope: OVR-2b, OVR-3, OVR-7, ROL-1 to ROL-7, CUS-1 to CUS-8, F3, F4, ACC-5a, ACC-5b.
Flagged here: **RUN-5, ACC-1d, ACC-3e, ACC-6**, with their reasons in §5. Escalated from the code
review: **CR1** (hop naming in the feed).
