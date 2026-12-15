# A node restored from its phrase, against its former peers' settlement channels

Tools used in [`../../evidence/s15dec-issue4-proof.md`](../../evidence/s15dec-issue4-proof.md).
None of them is part of Dassie. Labels: *source* (Dassie `610efe75`), *design choice*.

| File | What it does |
|---|---|
| `restore-test.patch` | One commit on Dassie `610efe75` (`git am`): a helper `Network::lose_data(index)` in `crates/dassie-peer/src/sim/mod.rs`, which empties everything a stopped simulated node persisted and keeps its key, and six targeted tests in `crates/dassie-peer/tests/restore.rs`. Run with `cargo test -p dassie-peer --test restore -- --nocapture --test-threads=1`. *Design choice:* a targeted test rather than a simulation seed, since no node simulation loses a node's data (*source:* `crates/dassie-node/src/sim/mod.rs`, `crash` and `start`), and Dassie keeps what a simulation finds as a targeted test (`spec/areas/testing.md`) |
| `repro.sh <checkout> <new state dir> <offset> <out dir>` | The whole dev-network run on Dassie's own `two-hubs` scenario, unpatched: payments between d5 and d6, d5 stopped and restored from its phrase on an empty data directory, three minutes watched, a STREAM payment and a hub withdrawal from it, then control 1 (the copy of its data made at the stop put back) and a payment. Prints the refusals and `ShortOfRoom` endings per peer and stops everything it started. Needs `sqlite3` and the checkout built as `../../notes/running-the-dev-network.md` says |
| `phrase.ts dN` | The test-realm phrase of dev node dN, derived from Dassie's public vanity table as `apps/dev/src/vanity.ts` does. `repro.sh` copies it into the checkout's `apps/dev/.i4/` to resolve `@dassie/wasm`, writes the phrase to a hidden file of its output folder, and deletes both at the end |

`repro.sh` also copies, and deletes at the end, `../s5-1-books/rpc.ts` and `opay.ts`,
`../s6-1-recovery/respawn.ts` (into `apps/dev/.i4/`) and `../s2-1-stream-pay/stream_pay.ts` with
Dassie's `tests/e2e/btp.ts` (into `tests/e2e/.i4/`, for its `#ws` import and node modules).

Traps found on the way:

- **The second `dassie setup` needs the phrase again** (`--passphrase-file` is required on every run;
  without it the CLI prints its usage and exits 1).
- **A restored core node comes back as a periphery node:** its hostname was in the lost data. Its
  owner RPC payments then fail with 401 (no hostname, no relay), so the run pays over STREAM from
  its BTP endpoint, which tests the route and room alone.
- **A STREAM payment with no route hangs** rather than failing: `repro.sh` stops it after 60 s.
