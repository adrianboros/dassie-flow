# S2.1 run log: deterministic simulation

How Dassie's deterministic simulation runs locally, one seed run and replayed. Labels:
**source** (Dassie `610efe75`) or **runtime observation**.

## Where it is (source)

`spec/areas/testing.md#the-runner-dassie-sim` and `#reproducing-a-failure`; `crates/dassie-sim/src/main.rs`.
The runner `dassie-sim` runs any simulation on any seed. Built with `--profile sim` (the test
profile with assertions on, `opt-level = 3`, `Cargo.toml` `[profile.sim]`). Simulations run on a
virtual clock with a seeded RNG, so a seed replays; no test and no CI run runs one (*source*,
`spec/decisions/no-simulations-in-tests.md`). It needs no dev environment, wallet or browser.

## Commands that worked (runtime observation, from `dassie/`)

Build (57 s on this machine after the dev environment had built most dependencies; plain cargo,
Rust 1.98.1, no Nix on this machine):

    cargo build --profile sim -p dassie-sim

List the simulations (23 listed, among them `node`, `node-stub`, `node-hub`, `peer`, `connector`,
`stream`, `hub`, `names`, `tripwire`):

    target/sim/dassie-sim list

Run one seed:

    target/sim/dassie-sim run node 12345

Output (runtime observation): `node 12345: 4 nodes, 3 bootstrap, StubHub(2); latency 16–36 ms, loss
9‰ …; chaos 35 s …: 8 payments and 1 outgoing …; nodes [2] cut off at 32 s for 63 s`, then
`pass in 70.46ms` and `reached … payments 8, prepares over a hub 169, settlements taken 28`.
Exit status 0.

Replay the same seed (runtime observation): two further runs printed output identical except the
timing; and its trace

    target/sim/dassie-sim explain node 12345                   # 592 lines
    target/sim/dassie-sim explain node 12345 --grep payment    # only matching lines

was byte-identical between two runs (SHA-256 prefix `264bca133f53ba9e`), starting
`1800000000000 start 0` then `PeerNode(NodeAdded(NodeId(...)))` lines (simulated clock in
nanoseconds, node, event). A range also runs: `target/sim/dassie-sim run node 1..6 --jobs 1`
passed seeds 1–5 (the range is half-open).

## For S6.1 (source, then inference)

- **Source:** a seed names its whole run: network size, faults, payments. A failing run prints its
  simulation and seed; `explain` prints the trace. A git commit's full SHA is also a seed.
- **Source:** `node-hub-currencies` (conversion across an XRP hub and a DSUSD hub), `node-hubs`
  and `hub` are the closest simulations to the plan's hub scenarios.
- **Inference:** the simulation fixes its own faults by seed; it cannot be pointed at a custom
  topology or at the dev scenarios, which are tooling and not simulated (`spec/areas/dev.md#tooling-is-not-simulated`).
  **Untested** whether the faults S6.1 wants can be drawn by any seed.
