# S2.1 run log: `periphery`

A core node (d1) and a periphery node (d2) pinned to it. One payment completed between them, but
**not from the wallet in the direction first tried**: that direction failed, and the failure is
the main finding. Labels: **runtime observation** unless marked *source* or *inference*.

**Revision.** Dassie `610efe75`, 8 Dec 2026, macOS. Commands:
[`../notes/running-the-dev-network.md`](../notes/running-the-dev-network.md).

## Setup

- **Command (runtime observation):**
  `node --run dev -- --scenario periphery --state-dir <state> --port-offset 20000 --no-proxy --headless`
  (a second start of the same state with `DASSIE_LOG=debug`, to read the failure below). Ready at
  `info periphery is running`.
- **Scenario (source:** `apps/dev/src/scenario/scenarios.ts`, `periphery`):** two nodes on the stub
  with unlimited trust; d1 is the only bootstrap node; d2 is set up without a hostname and pinned to
  d1 as its uplink.
- **Pages (runtime observation).** d1's wallet at `https://d1.localhost:25001/`. d2 has no
  hostname, so the dashboard links its wallet at `https://localhost:25002/` (not through
  `d2.localhost`), as `spec/areas/dev.md#scenarios` says (*source*).
- **d2's payment pointer (runtime observation):** `$<d2's node ID>.dassiepay.net`, with the wallet
  note "This address may reach no one … your node keeps no relay (DASSIE_RELAY names none)".
- **`dassie status` on d2 (runtime observation):** "a periphery node: it registers with no
  bootstrap node, and reaches the network through its uplinks"; uplink d1 "connected"; "Relay
  none, so Open Payments clients cannot reach the node".
- **Dashboard (runtime observation):** the graph drew d1 and d2 joined; d2's *Nodes* page
  listed d1 as peered.

## Attempt 1: d2's wallet pays `$d1.localhost:25001`: refused

Steps: d2 wallet, Send, pointer `$d1.localhost:25001`, amount 2.00 USD, Review.

- **Runtime observation:** the wallet showed an alert, "the other wallet refused, with 401". No
  quote was made. Repeated at debug log level with the same result.
- **Runtime observation (debug log):** at that moment d1 opened a connection to a public IPv4
  address on port 443, then pooled it for the host `<d2's node ID>.dassiepay.net`; then d2's
  RPC call failed with `InvalidArgument` and the same message. So d1 went to the public name of
  d2 on the internet, and did not reach d2.
- **Inference** (from *source* `spec/areas/payments.md#the-node-as-a-client` and
  `#a-node-without-a-hostname`): d1, as the receiver's authorisation server, looks up the client's
  wallet address and keys at d2's first name, the default front door's; in a dev run that name
  reaches nothing of ours, so d1 cannot verify the client and answers 401. **Untested** whether
  a front door of the run's own (S2.2) fixes it.
- **Consequence:** in `periphery` without a front door, a periphery node cannot pay an Open
  Payments recipient from its wallet, and nobody can pay its pointer. The dev run also **sends
  a request out to the public internet** (the front-door name resolves publicly), though only the
  synthetic node's name is in it.

## The completed payment: d1 pays d2 over STREAM, below the uplink

Because wallet-to-wallet Open Payments cannot reach d2, the payment was made at the
Interledger level, as Dassie's own end-to-end tests do (`tests/e2e/scenarios_test.ts`, function
`pay`; *source*): an owner RPC creates a BTP token on the payer and incoming-payment credentials on
the payee, and the reference JavaScript STREAM client (`ilp-protocol-stream` over `ilp-plugin-btp`)
sends. The script used is in `../harness/s2-1-stream-pay/` (it is not part of Dassie).

- **Command (runtime observation):** `node stream_pay.ts <state> d1 d2 2000000000`, which printed
  the destination `test.das.<d1 ID>.<d2 ID>.stream-stub.<token>` (so d2's ILP address sits
  beneath its uplink d1, *source* `spec/areas/connector.md#a-periphery-node`) and
  `sent 2000000000 of 2000000000`. 2,000,000,000 units = $2.00.
- **Balances afterwards (runtime observation, `dassie status`):** d1 98 USD, "the node owes 2 USD"
  on the stub peer; d2 102 USD, "owes the node 2 USD". d2's wallet showed "Incoming payment, open,
  +$2.00" ("open", since the credentials set no amount to close on).
- **No settlement (runtime observation):** both nodes reported `settlements 0 delivered`;
  the stub has none to make (the trap noted in the plan for the simple scenarios).
- A payment from d1 to itself with the same script also completed, as a check of the script.

## Attempt 2: d2 pays d1 over STREAM: rejected `T04`

- **Command:** `node stream_pay.ts <state> d2 d1 2000000000`. **Runtime observation:** the client
  failed, "Error connecting: Unable to establish connection, no packets meeting the minimum
  exchange precision of 3 digits made it through the path". d1's *Packets* page listed every
  packet from `peer:0` to d1's own address as `rejected T04` (To column empty), and d2's page
  the same packets as `rejected T04` forwarded to `peer:0`. d2's `status`: "20 fulfilled, 40
  rejected".
- **Not explained.** T04 means insufficient liquidity in ILP (*source* RFC 27 as used by the
  node); why d1 gave it for packets from a periphery peer to d1's own receiver, while d1 → d2
  worked and d1 ← d2 in `two-nodes` (both core) worked, was not traced. **Left for S2.2/S3.1.**

## Screenshots

`s2-1-screenshots/periphery-d2-wallet-after.jpg` (d2: $102.00, the incoming payment, the
"may reach no one" note).
