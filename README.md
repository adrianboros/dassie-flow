# Dassie Flow

AI-assisted exploration of distributed community payments on [Dassie](https://github.com/justmoon/dassie):
nodes, routing, liquidity and settlement.

Dassie Flow is a standalone research project and test-money demonstration. It asks whether an
application provider can run a Dassie node and integrate community payments across independently
controlled nodes, without taking custody of its users' funds. It runs on a local Dassie network
with test assets and synthetic participants only.

**Status:** scaffold. No experiment has run yet; this file is updated as the work lands.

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
