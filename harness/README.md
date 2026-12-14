# Harness

The demo orchestrator: it seeds the fixtures, drives payments through the local Dassie network
over Open Payments, and records what happened for the evidence and the network view.

- [`orchestrator/`](orchestrator/): the orchestrator's domain as a Phoenix LiveView application
  (collections, obligations, attempts, reconciliation, the provider behaviour and a mock adapter),
  with a property test for each money rule. See its `README.md`.
- [`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md): what the rules leave open, and where the domain stops
  short.
- The `s2-1-…`, `s2-2-…`, `s3-1-…` and `s3-2-…` folders hold helpers of earlier network runs.
- [`s5-1-books/`](s5-1-books/): read a dev node's books, hub accounts and packet links, set its fee
  and spread, and pay as its owner, over the owner RPC (used for D4, D5 and F5).
- [`s5-2-tools/`](s5-2-tools/): record hub events and XRP Ledger transactions, reduce them to
  settlement and hub-move tables, and snapshot an obligation's legs in the running harness (used for
  D3, F3 and D6).
- [`s5-3-front-door/`](s5-3-front-door/): resolve wallet addresses under a dev front door with the
  Open Payments SDK, check each answer's node signature with an independent verifier, and a
  stand-in dishonest front door (used for D7).
- [`s6-1-recovery/`](s6-1-recovery/): start a stopped dev node again on its data, list a node's
  grants, check grants and payments across a front-door domain change, and time a node's return
  (used for D8, D9, F2 and F6).
- [`network-view-feed/`](network-view-feed/): follow a running dev network's packets, hub events
  and XRP Ledger over the owner RPC into the network view's event format, and replay a recorded run
  log in Node (used for the network view, D2 and D4).
- [`s2-3-sdk-check/`](s2-3-sdk-check/): a throwaway Mix project that drives the Open Payments Elixir
  SDK through one payment against a dev node and records each operation.
