# Dassie Flow

A research record and test-money demo on [Dassie](https://github.com/justmoon/dassie), the
peer-to-peer Interledger node: nodes, routing, liquidity and settlement, tried on a local network.

It asks one question: **can an application provider run a Dassie node and integrate community
payments across nodes that other people control, without taking custody of its users' funds?**
The worked example is Kidgarten, a made-up app that collects payments from parents for a
kindergarten. The full answer, with its evidence, is in [`report.md`](report.md).

**Status:** finished, kept as a record of the work. It was an entry in the Interledger hackathon,
which ended on 19 December 2026: the work ran from 7 to 14 December, with checks and follow-up
tests until 18 December. It is not maintained software and no further changes are planned. It is
pinned to one Dassie commit (below); patches and harness may not apply to later revisions.
Everything ran on one laptop, on Dassie's fake XRP Ledger, with test assets and synthetic
participants only: nothing real, no real money.

## Who it is for

- **Dassie contributors:** reproducible findings against a pinned commit, each with its logs,
  several filed upstream (justmoon/dassie#870, #872 and #873; pull requests #871 and #874).
- **Open Payments implementers:** a working Open Payments flow against a node that is not Rafiki,
  and where it breaks. One finding: the Elixir SDK checks no response signature, so it accepted
  answers that a dishonest front door had forged ([`evidence/s5-3-d7.md`](evidence/s5-3-d7.md)).
- **Anyone asking whether a community could run its own payments:** the roles, the custody
  answer, the node economics and an honest list of what did not work.

## The answer in short

- **As an integrator, yes:** Kidgarten's app holds no node key and none of the users' funds, only
  grants each payer approved in their own wallet.
- **As a core node operator, yes, for its own funds only,** with a bounded credit to each peer.
- **As a front door operator, it holds no funds and no key, but it is not harmless:** it sees
  every request and, if it also runs the core node, is in a position to keep payments for payers
  whose client checks no signature (Dassie's own design text; not run here).
- **Limits found:** one cross-currency payment stops at about 49 USD, set by the converting node's
  inventory; periphery nodes needed a dev-only patch to pay as Open Payments clients.

Each point carries its label and evidence in [`report.md`](report.md).

## Start here

| To | Open |
|---|---|
| Read the findings | [`report.md`](report.md) |
| Browse every note and record as linked pages | `node docs-server/serve.ts`, then <http://localhost:8766/> ([`docs-server/`](docs-server/)) |
| Watch the recorded demo | `node presentation-v3/serve.ts`, then <http://localhost:8765/presentation-v3/> ([`presentation-v3/`](presentation-v3/)) |
| Run the network yourself | [`notes/running-the-dev-network.md`](notes/running-the-dev-network.md) |
| See how AI was used | [`report.md` §10](report.md#10-how-ai-was-used) and [`as-built/`](as-built/) |

Both servers need Node 26 (see Toolchain) and listen on loopback only. The docs server needs
`pnpm install` in its folder first.

## How to read this repository

Every statement in the notes, evidence and reports carries one of three labels:

- **Source**: in Dassie's spec or code, with the path and the revision.
- **Inference**: reasoned from sources, not yet observed.
- **Runtime observation**: seen in a run, with the run's log in `evidence/`.

## Layout

| Folder | What it holds |
|---|---|
| `notes/` | Learning notes per Dassie area, and how to run the dev network |
| `evidence/` | One file per experiment: commands, logs, screenshots, what was observed |
| `as-built/` | One record per work session: what it built, found and left, and how AI was used |
| `fixtures/` | Synthetic participants, organisations and collections, as JSON |
| `patches/` | Changes to Dassie (a demo scenario), each with the commit it applies to |
| `network-view/` | The animated view of what the network did during a demo |
| `harness/` | The demo orchestrator that drives payments through the network |
| `docs-server/` | A local server that shows this repository's Markdown as linked pages |

## Dassie revision

All work uses one pinned Dassie revision: Dassie's `main` as it stood when the project started.

| | |
|---|---|
| Repository | <https://github.com/justmoon/dassie> |
| Commit | `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` (on `main`, 3 Dec 2026, "Merge pull request #862 from justmoon/fix/pin-project-lite-yanked") |
| Recorded | 8 Dec 2026 |

## Toolchain

The versions Dassie itself uses at the pinned commit, and so does everything here:

| Tool | Version | Source |
|---|---|---|
| Node.js | 26 | `flake.nix` and `nix/ts.nix` (`pkgs.nodejs_26`) |
| pnpm | 11 | `flake.nix` and `nix/ts.nix` (`pkgs.pnpm_11`) |
| Rust | 1.98.1 | `rust-toolchain.toml` |

`.nvmrc` selects Node 26 for anyone using nvm (`nvm use`).

## Licence

[Apache-2.0](LICENSE).
