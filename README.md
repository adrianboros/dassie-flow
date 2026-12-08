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

## Dassie revision

All work uses one pinned Dassie revision, recorded here once it is chosen.

## Licence

[Apache-2.0](LICENSE).
