# S6.1 — D9, F2 and F6 as simulation seeds

Dassie's deterministic simulation (`dassie-sim`), as S2.1 ran it
([`s2-1-simulation.md`](s2-1-simulation.md)). Labels: *source* (Dassie, paths relative to its
repository), *inference*, *runtime observation* (logs in [`s6-1-logs/sim/`](s6-1-logs/sim/)).

**Every seed here replays at Dassie commit `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5`**, unpatched
(the shared checkout, clean): `cargo build --profile sim -p dassie-sim` reported the binary up to
date, then `target/sim/dassie-sim run <sim> <seed>` and `explain <sim> <seed>` from that checkout.
The seeds run Dassie without this repository's patches, which the dev-network runs had; the
simulations do not run the dev tooling or the front door those patches change (*source:*
`spec/areas/dev.md#tooling-is-not-simulated`). Plain cargo on
macOS, Rust 1.98.1, not Dassie's Nix dev shell (none on this machine), as in S2.1.

## What the simulations can and cannot stand for (source, then inference)

- *Source:* `spec/areas/testing.md#the-simulations`. The scripted `node-stub` run: the network
  forms; a node crashes and comes back, and must keep its peerings and balances (else *safety*);
  payments start; then "a node crashes mid-payment, with packets in flight: a sender, a hop or a
  receiver. It comes back", and every payment must complete (else *liveness*). Invariants of every
  state machine are checked after each step. A crashed node restarts "from its last good commit".
- *Source:* `node` runs real engine cores through seeded chaos (crashes, restarts, cuts,
  partitions, failed commits, lying peers) and a heal; payments started after the heal must
  complete. `node-hub-routes`: one node with two first hops to the same receiver, each in turn
  short of room.
- *Inference:* `node-stub` is F2 + F6 at the engine's level (a node down mid-payment, then back on
  its data); `node-hub-routes` stands for D9's second route (two first hops, one unusable). None of
  them models the demo's topology (periphery nodes pinned to one core node, a front door), and none
  restores a node from its phrase: a simulated restart is always from the node's own database, so
  part 2 of `s6-1-f6.md` has no simulated counterpart.

## Seeds (runtime observation, `seeds-summary.txt`)

| Case | Simulation, seed | Outcome | What it drew | `explain` trace, two runs |
|---|---|---|---|---|
| F2/F6: a node crashes mid-payment and comes back | `node-stub 1` | pass | 4 nodes, 2 bootstrap; 2 crashes; node 2 crashed with 3 Fulfills from node 0 not yet booked by it ("never reached 2's books: a crash"); all payments completed | 178 lines, SHA-256 `0c69330374b81b15…` both times |
| the same, another draw | `node-stub 7` | pass | 2 crashes | 194 lines, `b2ab588c6ea63849…` both |
| D9/F2 in chaos, over a hub stand-in | `node 3` | pass | 10 nodes, `StubHub(4)`; 9 crashes, 1 mid-payment; five nodes cut off at 131 s | 1225 lines, `47446276da27fdb8…` both |
| D9/F2 with a single bootstrap node (as d5 is in the demo) | `node 16` | pass | 12 nodes, **1 bootstrap**; 13 crashes, 3 mid-payment, 14 restarts; six nodes cut off | 1965 lines, `b7bc6da4be5c6fd1…` both |
| D9's second route | `node-hub-routes 1` | pass | 5 members of an XRP and a DSUSD hub; "node 1 with two first hops to node 4, each in turn short of room": 1 payment completed past a hop that refuses, 13 packets refused by the hop short of room, the hop carried again once its room was back | 912 lines, `4ce923ba9c4aa38a…` both |

Ranges (runtime observation): `dassie-sim run node-stub 1..201`: **200 runs, 200 passed**, 0
unsupported, 0 broke safety, 0 broke liveness; together 400 crashes and 142 Fulfills lost to crashes,
every payment completed (`run-node-stub-1..201.txt`). `dassie-sim run node 1..21`: **20 passed**,
together 117 crashes, 15 of them mid-payment, 108 cuts (`run-node-1..21.txt`).

To replay one, from a Dassie checkout at `610efe75`:

    cargo build --profile sim -p dassie-sim
    target/sim/dassie-sim run node-stub 1
    target/sim/dassie-sim explain node-stub 1 | shasum -a 256     # 0c69330374b81b15…

## What the seeds add to the runs on the dev network

- *Runtime observation, both:* a payment through a node that crashes is not lost and not doubled
  once the node returns on its data; the dev run (`s6-1-f6.md` part 1) and every seed above agree.
- *Inference:* the simulation checks this under far more crash timings than one dev run could
  (400 crashes in 200 seeds), with its invariants as the judge; the dev run adds what the
  simulation does not have: the pinned periphery parents, the front door, and the time a real
  network takes to come back (16–109 s here, on the dev environment's shortened timings,
  `DASSIE_DEV_TIMINGS=1`).
