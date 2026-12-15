# Draft issue 4, proved or refuted: a node restored from its phrase and its former peers' settlement channels

Date: 2026-12-15 (UTC) · Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5`, **unpatched** (none of
this repository's patches) · Dassie's own `two-hubs` dev scenario, offset 40000, `DASSIE_LOG=debug`,
dev timings · a targeted test on the peer crate's simulated network · tools:
[`../harness/s15dec-issue4/`](../harness/s15dec-issue4/) · logs:
[`s15dec-issue4-logs/`](s15dec-issue4-logs/).

Checks the draft in [`../notes/dassie-issue-drafts.md`](../notes/dassie-issue-drafts.md), section 4,
which came from one run on a patched dev network ([`s6-1-f6.md`](s6-1-f6.md), part 2). Labels:
*source* (Dassie at the revision above, paths relative to its repository, lines at that revision),
*inference*, *runtime observation* (this run's logs; times UTC). Test assets only. The dev node's
phrase used here was derived from Dassie's public vanity table and is not kept here.

## In short

- **Proved:** the former peer's next settlement is refused (400) for as long as it is sent, and it is
  sent for ever: source, a targeted test, and a run at the unpatched pin. It hits **every** former
  peer, not only the uplink: over a hub each peering settles once when it starts, so a node has a
  channel past sequence 0 with every node it ever peered with.
- **Reproduced at the unpatched pin:** the restored node ends its peerings with its former peers for
  room (`ShortOfRoom`), and a payment from it through them gets no answer. The draft's patches had
  nothing to do with it.
- **Not shown, and the source points elsewhere:** that the refused settlement is *why* the node is
  short of room. Over a hub the settlement message is a bare notice that books nothing on either
  side; refused or taken, it moves no money and no room. What the run shows besides the refusals is
  that the restored node's hub account lists **none** of the holds the hub shows toward it (1.803496
  XRP from its two former peers) nor its own (0.85465 XRP). Which of the two keeps room short is
  untested.
- **Refuted as worded:** "cannot pay at all". The restored node withdrew 5 XRP from the hub to its
  XRP Ledger account at once. It cannot pay *over Interledger through its former peers*.
- **Controls:** a copy of the data made when the node stopped brings everything back within a minute
  (run and test); a copy older than the last settlement fails like the phrase (test); a peer it never
  settled with is unaffected (test only: the dev network has no such peer, above).
- **Upstream:** `main` is still `610efe75` on 15 Dec 2026, so nothing upstream changes this. No issue
  or pull request covers it.

## 1. Upstream `main` and duplicates (runtime observation, 15 Dec 2026, 13:25 UTC)

| Check | Result |
|---|---|
| `git fetch origin` in the Dassie checkout; `git ls-remote origin main` | `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5`, the pin: **0 commits** after it, so no diff of settlement, hub or backup files to make. Tested at the pin only, which is upstream `main` |
| `gh search issues --repo justmoon/dassie` for `restore`, `phrase`, `passphrase`, `settlement channel`, `ShortOfRoom`, `backup`, `empty database`, `recover`, `channel`, `data directory`, `set up again`, `setup`, `resend` | **No duplicate.** Nothing on restoring or on a phrase-only node. Near but different: #544 (a daemon restarted in a test finds its data directory locked), #815 (a node stays peripheral), the `sim:` issues (none on data loss) |
| Merged pull requests that touch the rules involved (read, not changed) | #334 "Close idle settlement channels, keeping what stays on disk"; #140 "a settlement goes again once its node answers us"; #266 "a restart reopens no replay from a former peer"; #621 "a settlement over a hub is a bare notice, which the receiver always takes". None handles a peer that lost its data |
| Open pull requests #871, #874 (this project's) | About the front door and a refusal message; this case does not depend on them (run unpatched) |

## 2. Source: from the message to the refusal, and the sender's retry

*Source*, Dassie `610efe75`:

1. **Receiving** (`crates/dassie-peer/src/node/settle.rs`, `settlement_request`, lines 464–503):
   - lines 474–479: the sequence is read from the open channel with the sender, else from its closed
     row; **with neither, the answer is 409 "no accounts with the sender"**;
   - lines 481–484: `sequence <= settled_in` is a copy: acknowledged (200), not applied;
   - lines 485–488: **anything but `settled_in + 1` is refused, 400 "settlement out of order"**;
   - so a restored node, which makes a new channel at `Closed::NEW` (`settled_in = 0`,
     `crates/dassie-peer/src/channel.rs` lines 120–129) when it peers again
     (`open_channel_from`, `settle.rs` lines 130–161), takes only sequence 1 from anyone.
2. **Sending** (`settle.rs`):
   - `send_settlement`, lines 245–280: the next message is `settled_out + 1`, one at a time;
     `Err(Busy)` while one is on its way;
   - `on_settlement`, lines 351–393: a 400 raises `SettlementRefused` (the log line "the peer refused
     our settlement; it is kept and sent again later") and calls `settlement_failed`;
   - `settlement_failed`, lines 428–458: the message is kept and sent again after a backoff; after an
     answer (any status) it does not go early. **Nothing drops it.** The backoff runs from 1 s to 1 h
     in `Config::DEFAULT` (`crates/dassie-peer/src/config.rs` lines 278–279) and to 10 s in
     `Config::DEV` (line 313);
   - `channel_closes_at`, lines 198–221: a channel with a message on its way never closes, so the
     sender keeps it in memory, and its row on disk (`crates/dassie-node/src/store/schema.rs`, table
     `settlement_channels`: "Not tied to peer_nodes: a channel stays when its node leaves the table").
3. **The spec says the same** (`spec/areas/settlement.md`, settlement channels, line 190): "applies
   only the next sequence … and refuses anything else", and the sender sends "again until it is
   acknowledged, across restarts, never dropping it".
4. **Over a hub the message books nothing** (the part the draft's cause skips):
   - `crates/dassie-node/src/engine/core/settlement.rs`, `incoming_settlement`, lines 1466–1545:
     for a scheme whose messages do not book (`books_messages`, line 1485) nothing is checked or
     booked, the scheme's `handle_settlement` runs (line 1538), and the amount reported is 0
     (line 1542);
   - `crates/dassie-hub/src/member/scheme.rs` lines 1937–1955: the hub member scheme does not book
     messages, and its `handle_settlement` is `Ok(())`. Its comment (lines 1940–1945) names the
     failure the refusal here produces: refused, "the peer would send it again for ever, and the
     channel, which carries one settlement at a time, would never carry another". The scheme takes
     every notice; the sequence check one layer above refuses it first;
   - `spec/areas/settlement.md`, settlement hubs: the payee books a hold's funding "only then, from
     what the hub says", from agreed statements.
5. **No operator step forgets a channel** (`proto/dassie/owner/v1/transport.proto`, the `Request` message,
   lines 74–221: `ListSettlementChannels` = 98, and `TerminatePeering`, `BanNode`, `UnbanNode`; no
   method deletes or resets a channel). In the code a channel's row moves between open and closed
   only (`settle.rs` lines 156 and 225); nothing deletes it.
6. **The docs** (`apps/website/docs/node/backup/index.html`): "the phrase alone brings the node back
   with empty books" (line 53) and, of an old backup put back, it "may ask for or pay settlements
   again that already happened, and its peers may end their peerings with it" (line 169). The page
   does not say what a phrase-only restore does to settling with former peers.

*Inference* from 1–5: on a restored node every former peer's next settlement is refused for as long
as the peer runs, and the peer can send that peer no other settlement message meanwhile. With
production timings it is sent about once an hour once the backoff reaches its ceiling. The refusal
itself moves no money over a hub (4).

## 3. The simulation, and the targeted test instead

- *Source:* `dassie-sim` cannot express it. A crashed node in the node simulations comes back on its
  own store ("its clients are gone, its database stays", `crates/dassie-node/src/sim/mod.rs`
  lines 1359–1364; `start` reuses `node.store`, lines 1280–1291), and no run or act loses a node's
  data. So **no seed is recorded**: a seed would need a new act in the runner, which is a change to
  Dassie, not a seed. Dassie's own rule is that a case a simulation finds is kept by a targeted test
  (`spec/areas/testing.md`, the paragraph on deterministic simulation).
- What was done instead: a **targeted test on the peer crate's simulated network**
  (`dassie_peer::sim::Network`), with one helper added to it, `lose_data(index)`, which empties
  everything a stopped node persisted and keeps its key. Patch:
  [`../harness/s15dec-issue4/restore-test.patch`](../harness/s15dec-issue4/restore-test.patch)
  (one commit on `610efe75`, local branch, not proposed upstream). It runs the stub scheme, whose
  messages book what they state; with unlimited trust, so it judges the channel alone, not room.

| Test (`crates/dassie-peer/tests/restore.rs`) | What it shows (runtime observation, [`targeted-test-output.txt`](s15dec-issue4-logs/targeted-test-output.txt)) |
|---|---|
| `a_restored_node_refuses_its_former_peers_next_settlement_for_ever` | node 0 settled #1–#3 to node 1; node 1 loses its data and starts; they peer again; node 1's new channel is `(0, 0)`; node 0's next settlement is #4; **719 refusals in 2 simulated hours, every one `(4, 400)`**; never applied, never dropped; neither node ended the peering (unlimited trust) |
| `a_restored_nodes_own_settlements_read_as_copies` | the restored node's own settlements start again at #1; the former peer, at `settled_in = 2`, **acknowledges #1 and #2 as copies and does not apply them** (2 duplicates), applies #3. With the stub their amounts are lost to its books |
| `started_on_its_data_the_node_takes_the_next_settlement` (control 1) | started on its own data, the node takes #4 at once |
| `started_on_an_older_copy_the_node_refuses_what_skips_a_sequence` (control 1b) | a copy of the node's channels made before #3, put back: #4 is refused (400) as on the phrase |
| `a_peer_it_never_settled_with_is_unaffected` (control 2) | node 2, which never settled with node 1, settles #1 with the restored node 1 and it is applied, while node 0's #4 is still refused |
| `ending_banning_and_unbanning_leave_the_settlement_stuck` (control 3) | node 0 ends the peering, bans node 1 and unbans it: its #4 stays on its way, and refusals go on |

All six pass at the pin with the patch (`cargo test -p dassie-peer --test restore`, plain cargo on
macOS, not Dassie's Nix dev shell, which this machine does not have). `cargo fmt --check` and
`cargo clippy -p dassie-peer --tests --features sim` were clean.

## 4. The run at the unpatched pin (runtime observation)

`two-hubs` (*source:* `apps/dev/src/scenario/scenarios.ts`): d1–d4 validate an XRP and a DSUSD hub;
**d5** is in the XRP hub alone, d6 and d7 in both (bootstrap nodes), d8 in the DSUSD hub alone. So
d5's only peers are d6 and d7, over `hub-xrpl-testnet-xrp`. d5 was restored, as F6's node was the
XRP member of one hub. Unlike F6's node, d5 was a core node with a hostname; it came back as a
periphery node with d6 and d7 as its uplinks, since the hostname is in the data
(`apps/website/docs/node/backup/index.html`: "give the node your domain name again with `dassie
init`", not done here).

| Step | Result | Log |
|---|---|---|
| Ready, before any payment | d5's channels: with d6 **(1, 1)**, with d7 **(1, 1)**: each peering settled once at its start (d5: "settlements 2 delivered, 2 applied") | `01-channels-start.txt` |
| 4 × 1 XRP d6 → d5, 3 × 1 XRP d5 → d6 (owner RPC `quoteSend`/`sendPayment`) | all completed; d5–d6 channel **(7, 7)** both sides, d5–d7 (1, 1) | `02-*`, `03-*`, `04-channels-before-stop.txt` |
| d5 before | node ID `5pn3dttb…`; 1000.99978 XRP; ledger account 898.99999 XRP; hub account 7, 97.64514 XRP; holds paying 0.475 to d7 and 0.37965 to d6, taking 0.277343 from d6 and 0.475 from d7 | `05-d5-before.txt` |
| 13:33:52 d5 stopped (SIGTERM); its data copied (control 1) and moved aside; d5 started with the same command and environment on an empty data directory | | `06-restore-steps.txt` |
| 13:34:05 `dassie setup --passphrase-file <phrase> --hub none` | "Set the node up as 5pn3dttb…": **same node ID** | `07-setup.txt` |
| 13:34:15 `dassie setup --passphrase-file … --asset xrpl-testnet-account/0=<the network's ledger config> --scheme xrpl-testnet-xrp --scheme hub-xrpl-testnet-xrp=<the hub's config>` | config set, schemes added. The hub's rules were checked equal to those the sponsor d1 lists (`listHubFoundings`); both strings were read from the old data's config tables, as in F6, and are the network's, not the node's | `07-setup.txt` |
| 13:34:35 restored d5 | ledger account 898.99999 XRP and **hub account 7, 97.64514 XRP, as before**; peered with d6 and d7 at credit 0; **"Paying no holds", "Taking no holds"**; balance 999.64513 XRP (1.35465 less) | `08-d5-restored-status.txt` |
| the former peers, from the restart on | d6 re-peers, its method offer is answered 400 and then confirmed; d6 settles 0.576153 XRP toward d5 as **sequence 8**, d7 0.475 XRP as **sequence 2**; **each refused 400, 66 times each** by 13:44:50 (about every 10 s) | `d6-d7-about-d5-after-stop.txt` |
| | **d6 and d7 both log `reason=ShortOfRoom by_us=false`**: the restored d5 ended both peerings for room; d5: "4 peerings begun, 2 ended", both peers "credit 0 XRP … withdrawn for room", "0 delivered, 0 applied, 70 requested" | same; `11-channels-after-restore.txt` |
| 13:42 channels | d5: with d6 (0, 0), with d7 (0, 0). d6: (7, 8) sending, **52 attempts**; d7: (1, 2) sending, 51 attempts | `11-channels-after-restore.txt` |
| 13:44 holds, as each side's hub account shows them | **d6 pays 0.853496 XRP and d7 0.95 XRP in holds to account 7 (d5)**, and each still takes from d5's old holds (0.37965 and 0.475). d5's own hub status lists **none** of them | `13-holds-after-restore.txt` |
| 13:35 owner RPC payments d5 → d6 and d5 → d7 | 401 at once: the restored node has no hostname and no relay, so the receiver cannot fetch its client keys (the known periphery limit, not this issue) | `09-*` |
| 13:35:36 STREAM from d5's BTP endpoint to d6, 0.1 XRP (`stream_pay.ts`) | **no answer in 9 minutes**; stopped by hand. The same tool paid d6 → d7 at once | `10-restored-stream-pay.txt` |
| 13:42:33 `dassie hub withdraw hub-xrpl-testnet-xrp 5` on the restored d5 | **done within 45 s**: ledger account 903.99999 XRP, hub account 92.64479, "5.00034 XRP withdrawn" | `12-restored-hub-withdraw.txt` |
| 13:44:51 **control 1:** d5 stopped, the copy made at the stop put back, d5 started | within 60 s: a core node again at `d5.localhost`, **d6's #8 and d7's #2 applied** (d5: "2 applied"; channels (8, 7) and (2, 1)); both peers' messages delivered; every hold listed again (taking 0.853496 and 0.95, paying both); balance 1000.99943 XRP, which keeps the 5 XRP its restored self withdrew | `14-control1-copy.txt` |
| 13:46 from the copy, d5 → d6 0.1 XRP by STREAM, and by owner RPC | both completed | `14-control1-copy.txt` |

Seen besides (runtime observation, not judged): the restored node logged that the XRP/RLUSD pool at
a mainnet address "has no rate yet" (it had lost the dev network's rate settings with its data); and
d6's first method offer to it was answered 400 before the method was confirmed.

The clean-state rerun of the same steps by
[`../harness/s15dec-issue4/repro.sh`](../harness/s15dec-issue4/repro.sh) is in §6.

## 5. The draft's claims, judged

| # | Claim in the draft | Evidence | Label | Verdict |
|---|---|---|---|---|
| 1 | Set up from its phrase alone on an empty data directory, the node gets its node ID, XRP Ledger account and hub account back with their balances | same node ID; ledger 898.99999 and hub 97.64514 XRP before and after (§4); backup page | runtime observation; source | **proved**, with a correction: holds toward and from its peers are not listed by the restored node, so its total reads 1.35465 XRP lower |
| 2 | It then peers with a node it settled with before | re-peered with d6 and d7 within seconds (§4); test | runtime observation | **proved** |
| 3 | The former peer keeps sending a settlement with the sequence their channel had reached | d6 #8, d7 #2 (each its `settled_out + 1`), resent 66 times each; `settle.rs` 245–280, 428–458 | runtime observation; source | **proved**. Precisely: the peer's *next* sequence, and every former peer, since each hub peering settles at its start |
| 4 | The restored node refuses it each time (400) | 132 refusals, all 400; `settle.rs` 485–488; test: 719 × `(4, 400)` | runtime observation; source; test | **proved**. Before the pair peers again, with no channel row at all, the answer would be 409 (`settle.rs` 479): *source only* |
| 5 | … for ever ("refused for ever") | nothing drops a message (`settle.rs` 428–458; spec line 190); a channel with a message on its way never closes (198–221); test: 2 simulated hours | source; test | **proved** at source and test level; the runs watched 10–13 minutes |
| 6 | The peering ends for want of room (`ShortOfRoom`) | both peerings ended by the restored node, `ShortOfRoom` (§4), as in F6 | runtime observation | **proved** as an observation, at the unpatched pin |
| 7 | … *because* of the refused settlement (the draft's "Cause") | over a hub the message books nothing and the scheme takes every one (`settlement.rs` 1466–1545, `member/scheme.rs` 1937–1955); the restored node's hub account lists none of the 1.803496 XRP of holds the hub shows toward it; the stub test has the refusals without any ending | source; runtime observation | **not shown**. The refusal is real but by the source cannot itself move room over a hub. Whether the lost view of the holds, the stuck channel, or both keep room short is untested |
| 8 | Six payments refused at the quote (F6) / it cannot pay through the former peer | at the pin: STREAM to d6 unanswered in 9 min; owner RPC payments fail for an unrelated reason (401, no hostname or relay) | runtime observation | **proved** for paying over Interledger through former peers |
| 9 | For a periphery node pinned to one uplink, "it cannot pay at all" | `dassie hub withdraw` moved 5 XRP to its ledger account in under 45 s | runtime observation | **refuted as worded**: it cannot pay through its former peers; it can move its money on the ledger |
| 10 | The owner RPC has no method that resets or forgets a channel; neither operator can fix it | `transport.proto` request list; rows only move between open and closed (`settle.rs` 156, 225); test: terminate, ban, unban leave #4 stuck | source; test | **proved** (no step found; the former peer's restart was not tried, and by source keeps the row) |
| 11 | The owner's wallet shows no reason | not looked at; `dassie status` shows "withdrawn for room" on both peers | runtime observation | **not shown** (not checked) |
| 12 | Not tried in F6: a peer it never settled with | test: unaffected. Dev network: no such peer exists, since every hub peering settles at its start | test; runtime observation | **partly**: true, but in practice that means a node it never peered with |
| 13 | Not tried in F6: a restore from a copy of the data directory | the copy made at the stop: everything back within 60 s, pays again (run and test). A copy older than the last settlement: refused as on the phrase (test) | runtime observation; test | **proved** (a fresh copy fixes it; an old one does not) |
| 14 | Not tried in F6: spending or withdrawing the balances another way | hub withdrawal works (#9) | runtime observation | **proved** |
| 15 | Seen on a dev network with this project's patches, once | reproduced unpatched on Dassie's own scenario; upstream `main` is the pin; no duplicate | runtime observation | **proved** independent of the patches |
| new | The restored node's own settlements start again at #1, and the former peer takes them as copies without applying them | test (stub); over a hub they book nothing anyway (source, as #7) | test; source; inference | **proved** in the test; harmless over a hub by source, *inference* |

**Still inference:** that a restored node stays unable to pay through its former peers for longer
than the 10–13 minutes watched (by source the refusals never stop, but what keeps room short is not
established); what keeps room short (#7); that production behaves as the dev timings did apart from
the pace; that the restored node's hub account would list the holds again by itself.

## 6. Reproduction steps

From a clean state, with a Dassie checkout at `610efe75`, Node 26 and pnpm 11 (Dassie asks for its
Nix dev shell; these runs used plain cargo on macOS):

    git -C dassie worktree add --detach ../dassie-i4 610efe75602a6b7e6ecbf0b3de6605c39c51a8c5
    cd ../dassie-i4
    . ~/.nvm/nvm.sh && nvm use 26 --silent
    pnpm install --frozen-lockfile && node --run build:wasm
    cargo build --bin dassie
    cargo build --locked -p dassie-node --features testing --example fake_ledger

**The targeted test** (seconds; no dev network):

    git am ../dassie-flow/harness/s15dec-issue4/restore-test.patch
    cargo test -p dassie-peer --test restore -- --nocapture --test-threads=1

**The dev network** (about 10 minutes; ports from the offset up, see
`../notes/running-the-dev-network.md`; `sqlite3` on the path):

    ../dassie-flow/harness/s15dec-issue4/repro.sh "$PWD" ~/dassie-dev/i4-$(date +%s) 40000 /tmp/i4-out

It starts `two-hubs`, makes the seven payments, stops d5, keeps a copy of its data, restores it from
its phrase on an empty data directory, gives it the network's ledger and hub configuration, watches
three minutes, tries a STREAM payment and a hub withdrawal, puts the copy back (control 1), pays
again, prints the refusals and the `ShortOfRoom` endings per peer, and stops everything it started.

**Run once from a clean state** (runtime observation, 13:47–13:55 UTC, a new state directory, the
same worktree; [`s15dec-issue4-logs/clean-rerun/`](s15dec-issue4-logs/clean-rerun/)): the seven
payments completed; after the restore d6 resent **sequence 8** and d7 **sequence 2**, each refused
**31 times** (400) by 13:55; d6 and d7 each logged one `ShortOfRoom by_us=false`; the restored d5's
channels were (0, 0) and its hub status "no holds" while d6 and d7 showed holds of 0.992784 and
0.95 XRP toward account 7; the STREAM payment from it got no answer in 60 s; the 5 XRP withdrawal went
through; from the copy, d5 applied both waiting settlements, listed the holds and paid d6 by STREAM.
The script then reported nothing of its run left running.

## 7. The issue text, corrected

To paste in place of section 4 of the draft, once the owner has read it:

---

**Title:** *A node set up again from its phrase cannot settle with any peer it settled with before*

**What happens.** A node set up again from its phrase alone, on an empty data directory, gets its
node ID, its XRP Ledger account and its hub account back with their balances, as the backup page
says. It peers again with the nodes it peered with before. Each of them has a settlement channel
with it past sequence 0 (over a hub every peering settles once when it starts), so each sends its
*next* settlement, say #8, and the restored node, whose new channel expects #1, answers 400
"settlement out of order". The peer keeps it and sends it again for ever. In our runs the restored
node then ended every one of those peerings for want of room (`ShortOfRoom`) and could not pay
through them. It could still withdraw from the hub to its XRP Ledger account. Put back from a copy of
its data made when it stopped, the same node applied the waiting settlements within a minute and
paid again.

**Where.** `crates/dassie-peer/src/node/settle.rs`, `settlement_request` (lines 481–488 at
`610efe75`): a sequence at or below `settled_in` is a copy, anything but `settled_in + 1` is refused.
The sender never drops a message (`settlement_failed`, lines 428–458) and a channel with one on its way
never closes (`channel_closes_at`). The owner RPC has no method that forgets or resets a channel. Over
a hub the message is a bare notice the hub member scheme always takes (`dassie-hub`,
`member/scheme.rs`, `handle_settlement`, whose comment describes exactly this outcome); the refusal
comes from the sequence check before the scheme sees it.

**Also.** The restored node's own settlements start again at #1 and its former peers take them as
copies, without applying them (harmless over a hub, which books nothing from them). And the restored
node's hub account lists none of the holds its former peers keep toward it, nor its own toward them,
though the hub shows them. We do not know which of the two, the stuck channel or the holds it no
longer sees, keeps its room short: the refused notice itself books nothing.

**How it showed.** Dassie's `two-hubs` dev scenario at `610efe75`, unpatched: d5 (XRP hub only, peers
d6 and d7) made and received a few payments, was stopped, and was set up again with `dassie setup
--passphrase-file` on an empty data directory, then given the network's ledger and hub
configuration. d6 resent its #8 and d7 its #2, each refused 66 times in about 10 minutes (dev
timings); d5 ended both peerings with `ShortOfRoom`; a STREAM payment from d5 got no answer in 9
minutes; `dassie hub withdraw` worked. A reproduction script and a targeted test on
`dassie_peer::sim::Network` (with a helper that empties a stopped node's store) are at
<link to this repository's `harness/s15dec-issue4/`>.

**Where the docs and this differ.** The backup page says the phrase brings back the node ID, the XRP
Ledger accounts "with what they hold" and the hub keys, and that the node "starts with empty books".
It does not say that the node then cannot settle with any node it peered with before, which for a
periphery node pinned to its uplinks means it cannot pay over Interledger at all until it has a new
peer.

**Options** (a choice for the maintainers, so no pull request):

1. A node with no channel row for a peer takes that peer's first sequence as the channel's start.
   This weakens exactly-once delivery for a node that lost its data, which may be acceptable since it
   lost its books too, and over a hub the message books nothing anyway.
2. The former peer resets the channel when the other node shows it has none (a flag in the peering
   handshake), dropping what was on its way.
3. An owner RPC method to forget a channel with a named node, used by hand after a restore.
4. Keep the rule and say it: the backup page and `spec/areas/settlement.md` state that a node
   restored from its phrase alone cannot settle with former peers, and that a fresh copy of the data
   directory is what keeps that.

Whichever is chosen, the holds the restored node no longer lists may need their own answer.

Seen on 0.4.5 (`610efe75`), which is `main` on 15 Dec 2026.

---
