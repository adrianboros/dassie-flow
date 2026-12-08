# Front doors: Open Payments for nodes without a public address

How an ordinary Open Payments client reaches a Dassie node that has no hostname, what the front
door in between can and cannot see or do, and what a wallet address under a front door's domain
depends on.

**Revision.** Every *source* tag is at Dassie commit `610efe75` (the pin in `README.md`); paths are
relative to the Dassie repository. Labels: **source**, **inference**, **untested**. Nothing was run
for this note.

Read with: [network.md](network.md) (periphery nodes, relays), [peer-protocol.md](peer-protocol.md)
(relayed streams, tunnels).

## What a front door is

- A mode of the `dassie` binary, `dassie front-door`: **no node**. No ledger, no wallet, no
  database; of the peer protocol only the reads of the registrars' name lists. *source:
  `spec/areas/http.md#front-doors`*
- It serves `<node ID>.<domain>` and `<name>.<domain>` under a wildcard certificate (`*.<domain>`,
  read from files). The default domain is `dassiepay.net`; anyone can run another. *source: same*
- It is a **relay and a client in one**: a node names it as its relay (`DASSIE_RELAY`: its ID, URL
  and key) and keeps a QUIC connection to it; the front door opens relayed streams with purpose
  `payments` on that connection and runs TLS inside them **pinned to the node's key**. *source:
  same, `spec/areas/node.md#a-chosen-relay`*
- It proves a key of its own, which signs nothing else. *source: `spec/areas/http.md#front-doors`*

## What it does and does not do

| Does | Does not | Label |
|---|---|---|
| Pass on **Open Payments routes only** (the node's own predicate), with `Host` unchanged | Serve the wallet, `/api/*`, `/rpc`, BTP or the discovery document; pass upgrades; forward ILP packets; answer peer requests (404) | source: `spec/areas/http.md#front-doors`, `#relayed-streams` |
| Return the node's status and body, so the node's signature still verifies; only JSON, via a header allowlist | Let a node set cookies, serve a page, a download or a non-JSON body on its names (502) | same |
| Serve its own static page at a name's root, and its own **consent page** at `/gnap/interact/{id}/{key}` that polls the grant's signed state and forwards the browser once the owner approved | Create payments, hold grants or approve anything: the owner approves in their own wallet on `localhost` or in a paired owner app | same, `spec/designs/periphery.md#6-owner-apps` |
| Read the registrars' name lists and take a name's holder by the same quorum rule as a node (n − f of the configured registrars) | Hold names itself, or decide which names a node answers to | `spec/areas/http.md#front-doors`, `spec/areas/network.md#holders` |
| Take QUIC-over-WebSocket tunnels on its relay host (`relay.<domain>`) so nodes without UDP keep it as their relay | Carry anyone else's relay requests (refused) | `spec/areas/http.md#front-doors` |
| Rate-limit per client, bound connections and nodes | Tell the node which client a request came from: the node counts every request through it as one client | same |

- **What it sees.** It terminates TLS, so it reads requests and answers, **including the STREAM
  secret of an incoming payment**. A client that does not check the node's signature trusts it.
  *source: `spec/areas/http.md#front-doors`, `spec/decisions/core-and-periphery.md#accepted`*
- **What it cannot do to a checking client.** The node signs its responses with its node key; a
  Dassie-aware client checks the key against the node ID in the name (or the name's holder in its
  own view), so the front door cannot impersonate the node to it. *source:
  `spec/decisions/core-and-periphery.md#decision`, `spec/areas/http.md#front-doors`*
- **Availability.** A node without a connection to it is 503 at its name; a front door reaches only
  nodes that chose it as their relay (reaching others via records and home nodes is not built).
  *source: `spec/areas/http.md#front-doors`, `spec/roadmap.md#periphery`*

## The default relay

- A node **without a hostname**, with `DASSIE_RELAY` unset, keeps the `dassiepay.net` front door as
  its relay (built into the binary), so it answers at `<node ID>.dassiepay.net` with no
  configuration. A node with a hostname does not, and answers under its own name. An empty
  `DASSIE_RELAY` opts out. A live-realm node keeps no default relay. *source:
  `spec/decisions/default-relay.md`, `spec/areas/node.md#a-chosen-relay`*
- **Tests and the dev environment set `DASSIE_RELAY` empty**, so they never depend on the public
  front door. *source: `spec/decisions/default-relay.md`*
- The project's machine learns which nodes are online, from which address and since when.
  *source: `spec/decisions/default-relay.md#accepted`*

## Names

- **Built, test realm only.** A node's owner registers a name with the bootstrap nodes as
  registrars (commit-and-unseal, earliest commitment wins); a holder is whoever a quorum of the
  configured registrars' fresh lists names. Names are free and throttled; fees are not built; the
  `live` realm has names off. *source: `spec/areas/network.md#names`, `#holders`*
- A node answers at a name under the default domain, and under another front door's domain only
  when its owner names that front door there. *source: `spec/areas/http.md#front-doors`*

## What a wallet address under a front door depends on

| Address form | Moves with | Survives a change of front door? | Label |
|---|---|---|---|
| `<node ID>.<front door domain>` | the front door's domain and the node's choice of relay | no: a new front door means a new domain | inference from `spec/areas/http.md#front-doors` |
| `<name>.<front door domain>` | the registrars' lists (the name) and the domain | the name survives; the domain part does not | inference from `spec/areas/network.md#names`, `spec/areas/http.md#front-doors` |
| The node's own hostname (a core node, or a node with a hostname) | the owner's domain | yes, front doors are not involved | source: `spec/decisions/default-relay.md` |

*inference:* an application provider can run a front door under its own domain and give periphery
nodes addresses there without holding any node key; but those addresses are tied to the provider's
domain, and clients that do not check signatures trust the provider with incoming payment secrets.

## In the dev environment

- A front door is not a dev scenario one picks: it is an option a test passes
  (`ScenarioOptions.frontDoor`), implemented in `apps/dev/src/front_door.ts`; the node-level tests
  are in `crates/dassie-node/tests/front_door.rs`. *source: those paths*
- *untested:* how a client resolves `<node ID>.<domain>` on a local network with no DNS for the
  dev domain, and whether every dev hostname sits under `localhost`.

## Checked statements

| Statement | Verdict | Basis |
|---|---|---|
| A front door is a relay that gives periphery nodes a wallet address `<node ID>.<domain>`; the node signs its answers | **Confirmed** | source: `spec/areas/http.md#front-doors`, `spec/decisions/core-and-periphery.md` |
| Human-readable names are on the roadmap | **Corrected:** names are built for the test realm; only fees and the live realm wait | source: `spec/areas/network.md#names` |
| The front door creates payments and holds grants | **Corrected:** it passes Open Payments on and shows its own consent page, which follows the node's signed grant state; the owner approves in their own wallet or a paired app | source: `spec/areas/http.md#front-doors`, `spec/designs/periphery.md#6-owner-apps` |
| A front door operator holds no keys | **Confirmed for node keys;** it holds its own key, and reads incoming STREAM secrets | source: `spec/areas/http.md#front-doors` |
| A community keeps its addresses when the hosting app changes | **Holds only for addresses not under the provider's domain:** a node-ID or name address under a provider's front door moves with that domain. *untested* by a change of front door | inference from the sources above |
