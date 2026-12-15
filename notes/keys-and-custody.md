# Keys and custody

Dassie revision: `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` · Reading only; nothing was built or run
for this note. One later run bears on section 3 and is marked there as a *runtime observation*;
three lines of the by-role table were corrected at the final gate (14 Dec 2026,
`../evidence/s6-2-final-gate.md`).

The custody judgment on top of [`keys-inventory.md`](keys-inventory.md). Row numbers (1–28,
B1–B6, R1–R5) are the inventory's. Paths are relative to the Dassie checkout.

**Labels.** *Source* is Dassie's spec or code at the revision above, with the path. *Inference*
is a conclusion drawn from source and says so. The one *runtime observation* is in section 3, with
its evidence file.
*Not found* means the files read do not show it.

## Spot-check of the inventory

Checked against the cited files, starting with the rows the answers below rest on: rows 1, 2, 3,
5, 6, 12–16, 17, 18, 28; the `NodeSecret` variants and `is_frozen`; the `node_key` and
`setup_token` tables and `SECRET_COLUMNS`; `set_node_key_once`; `verify_setup` and
`verify_login`; `Wallet::from_entropy`; `ValidatorKeys::derive`; `member_key`; `own_xrpl_account`
and `create_asset`; `deriveCredentials`, `submitSetup` and `submitLogin`; `read_key` in
`passphrase.rs` and `wallet_from_file`; B1, B2, R1, R2.

Two rows were corrected, both small:

- **Row 3:** the browser derives the node key at every login as well as at setup
  (`apps/wallet/src/auth.ts:39-77`: `submitLogin` calls `deriveCredentials`, which derives the
  node key and then the proof from it); only the proof is sent at login. The row said "derived at
  setup".
- **Row 28:** the passphrase file is wiped from the reader's memory, not from disk; it stays where
  the owner put it, and a market maker's config names it and reads it at each start
  (`spec/areas/node.md` "The `dassie` command"; `crates/dassie-cli/src/market_maker/config.rs:448-463`).
  The row read as if the file were consumed.

Everything else checked matched its citation. The *not found* items stay not found; none of them
bears on custody.

## 1. What a running node holds, and what only the owner's browser holds

### The node holds every secret it ever uses, from one 32-byte key

*Source.* The node key is stored as a plaintext 32-byte seed, `node_key.private_key`
(`crates/dassie-node/src/store/schema.rs:79-83`; `spec/areas/node.md` "Secrets at rest"). Every
other secret of Table 1 is a `NodeSecret` path below it, and `NodeKey::secret` derives any of them
from the key alone (`crates/dassie-identity/src/paths.rs:113-173, 242-247`): the XRP Ledger
account entropy (row 6, `paths.rs:268-274`, used in `crates/dassie-node/src/engine/core/schemes.rs:523-529, 585-600`),
the hub member key (row 16, `crates/dassie-hub/src/member/mod.rs:127-141`), the validator and
sponsor keys (rows 12–15, `crates/dassie-hub/src/escrow/keys.rs:38-60`), the Open Payments client
key (row 7), the STREAM receiver secrets (row 8) and the login secret (row 5,
`crates/dassie-node-core/src/setup.rs:146-148`, `verify_login` derives it from the key). Beside
these the database holds, in plaintext, the TLS key, the ACME credentials, the setup token until
setup is done, and the STREAM shared secrets of payments (rows 17, 19, 20, 23); bearer tokens
only as hashes (rows 18, 21, 22; `spec/decisions/secrets-at-rest.md`).

*Source.* "Nothing but the node key hangs off the master seed directly, and the node never has
the master seed: only the browser holds the phrase and the master seed, during setup and login"
(`spec/areas/identity.md` "Seed paths", last paragraph before "Users of the tree"). Setup sends
the node key; login sends the proof (`spec/areas/http.md` "Security model",
"The passphrase never leaves the browser").

### This resolves the open question about ledger keys

The question was whether the node holds the ledger account keys, since the spec says only the
node key reaches the node while the ledger keys also derive from the passphrase. Both statements
are true and not in tension:

*Source.* The ledger account keys derive from the passphrase *through* the node key:
phrase secret → master seed → `node` → `node/xrpl/<network>/account/<index>`
(`spec/areas/identity.md` "Derivation chain" and "Seed paths"; `paths.rs:162-172`). The node
re-derives them from its stored key when it builds each XRPL account and each hub account
(`schemes.rs:523-529, 585-600`), and signs ledger transactions with them
(`crates/dassie-xrpl/src/keys.rs:244-269`, `Wallet::from_entropy`; `crates/dassie-xrpl/src/account.rs:649-680`).

*Inference.* For custody, the node key **is** the spending key. Whoever holds the database holds
everything needed to move the node's funds on the XRP Ledger and in its hubs, and to act as the
node toward peers, hubs and other wallets. The phrase adds nothing the node lacks in its realm;
what it adds is portability (section 3) and the same secret's node in the *other* realm
(`identity.md` "Derivation chain": the realm is HKDF info, "one secret is a different node in
each realm").

### What only the owner's browser holds

*Source.* The phrase and the master seed, in WASM memory, during setup and login, never stored
(`spec/areas/wallet.md` "Key derivation", last bullet; `identity.md` "Seed paths"). The session
token, as a cookie; the node keeps its SHA-256 (row 18, `crates/dassie-node-core/src/session.rs:36-62`).

*Source.* The browser holds nothing the node cannot derive, except the phrase itself: the node key
and the login proof it computes at login are the node's own (`seed.rs:100-112` test; `verify_login`).

*Source, the caveat that matters for a hosted node.* The wallet page that takes the phrase is
served by the node itself, on its own origin (`spec/areas/desktop.md` "The window";
`spec/areas/http.md` "Same-origin rule"). "Signed or independent frontends, so that the wallet
need not trust the node that serves it with the passphrase, stay future work"
(`spec/decisions/secrets-at-rest.md`, last line). *Inference:* whoever controls the files or the
binary a hosted node serves can change the wallet page and read the phrase the next time the owner
logs in. So "only the owner's browser holds the phrase" is a property of an honest node's code,
not something the host is kept from.

### Hosts that hold the phrase itself

*Source.* An owner who uses `dassie setup --passphrase-file` keeps the phrase on the node's host
at least until setup; a market maker's config names the passphrase file and reads it at each
start, so that host keeps the phrase for as long as the market maker runs (row 28;
`spec/areas/node.md` "The `dassie` command"; `spec/decisions/headless-setup.md`). *Inference:*
such a host holds strictly more than a node does: the phrase gives the other realm's node too.

## 2. What someone with root on the host can do

All *inference* from the sources above unless labelled; root reads any file and any process
memory, so the 0700 directory and 0600 database (`node.md` "Secrets at rest") are no barrier.

| # | With | Can | Source behind it |
|---|---|---|---|
| H1 | `node_key.private_key` from the database | derive the node's XRP Ledger account keys and sign ledger transactions as the node: move the owner books' funds anywhere | `schema.rs:79-83`; `paths.rs:268-274`; `keys.rs:244-269` |
| H2 | the same | derive the hub member key and act as the member: withdraw what the node has in each hub to any destination a withdrawal names | `member/mod.rs:127-141`; `schemes.rs:512-520` (the member key and a disbursal destination are built from the node key) |
| H3 | the same | derive the login secret and post a valid login proof: a session as the owner from any client that reaches the HTTPS listener and sends `Origin` equal to `Host` (the rule binds browsers, not a script) | `setup.rs:146-148`; `spec/areas/http.md` "Same-origin rule", "Login and logout" |
| H4 | the IPC socket | every owner RPC call without any key: Send, settings, revoking sessions, pairing a device for lasting remote access ("Whoever can open the socket is the owner") — *source* | `spec/areas/rpc.md` "IPC socket", "Paired devices"; `node.md` "`dassie pair`" |
| H5 | a copy of the data directory | run the node's identity elsewhere (R2); the per-directory lock does not stop a copy on another host | `node.md` "One node per data directory"; inventory R2 |
| H6 | the wallet's files or the node binary | serve a changed wallet page and capture the phrase at the owner's next login; with the phrase, the same secret's node in the other realm | `secrets-at-rest.md` last line; `desktop.md` "The window"; `identity.md` "Derivation chain" |
| H7 | a validator's or sponsor's node (rows 12–15) | one validator's escrow signature and payout signatures, or the sponsor's escrow master key: a share of a hub's money moves, never alone (3 of 4 signatures move escrowed money) | `escrow/keys.rs:25-60`; `escrow/keys.rs:83-91` |
| H8 | the TLS key and ACME credentials (rows 19, 20) | impersonate the node's HTTPS listener to browsers and plain Open Payments clients; Dassie-aware clients still check the node-key signature on answers | `spec/areas/payments.md` "Signed responses" |

What root **cannot** do from what is there, *source* unless labelled:

- Recover the phrase or the master seed from the node: they are not on the host, unless a
  passphrase file is (section 1), or H6 is used.
- Use a browser's existing session: only hashes are stored (row 18). *Inference:* moot, since H3
  and H4 give new sessions.
- Act as a client that holds a GNAP token or a BTP token: hashes only (rows 21, 22).
- Be revoked. *Not found:* no rotation or revocation of the node key, in `spec/areas/identity.md`,
  `spec/areas/node.md`, `spec/decisions/phrase-format.md` or `spec/decisions/secrets-at-rest.md`.
  *Inference:* the frozen paths rule it out under the same identity: the XRPL accounts, hub keys,
  Open Payments key and node ID all derive from the node key (`paths.rs:186-199`; `identity.md`
  "Derivation chain": "No step … may change, or the same phrase would give a different node"). An
  owner who learns a host was compromised can only make a new phrase, a new node with a new ID and
  new accounts, move what is still there, and peer again.

## 3. Who can restore a node

*Source.* Two things restore a node (inventory B1, B2, R1, R2):

- **The phrase** (R1), on any host: the same node ID, XRPL accounts, hub keys and Open Payments
  key; empty books, no peerings, no settings, no paired devices.
- **A copy of the data directory** (R2), on the same or another host: identity, books and
  everything else as of the copy.

So the restorers are: the owner, from the phrase, and anyone holding a data-directory copy: the
host, whatever backs the host up, and whoever receives a backup. The owner can also take a copy
if the host gives one.

*Inference.* Restoring from the phrase does not evict the host's copy: both derive the same keys,
and nothing tells peers, hubs or the ledger which one is the owner's. Two nodes of one identity on
different hosts are what `node.md` "One node per data directory" warns of, and the lock does not
reach across hosts. So for a hosted node, "the owner keeps the phrase" means the owner can
*continue* elsewhere, not that the owner can *take the node back*: what the host's copy can do
(section 2) it can still do after the restore, until the funds are gone.

*Source.* The books are not restored by the phrase (B1), so a node restored from the phrase alone
sees its hub balances again (the hub answers for an account by its key, `spec/decisions/promotion-to-core.md`
"What a core node does is forward") but its peerings and open payments are gone (R1, step 7).

*Runtime observation* (one restore, of the periphery node d10 on a local dev network, once;
`../evidence/s6-1-f6.md`, part 2). What was shown: after `dassie setup --passphrase-file` on an
empty data directory, and after the ledger and hub configuration was given again, the node had
the same node ID, and its XRP Ledger account and its hub account read the same balances as before
(851.137642 and 95.936658 XRP). Its grants, its incoming and outgoing payments and its holds were
gone. In the 13 minutes watched it made no payment: its former uplink sent it the same settlement
(sequence 4) 90 times and it refused each with status 400, and the peering ended for want of room,
twice. A later run (`evidence/s15dec-issue4-proof.md`, 15 Dec 2026) showed that the restored node **could withdraw** from the hub to its ledger account (5 XRP, *runtime observation*), so it holds its funds; a copy of its data made when it stopped brought everything back within a minute. What was **not** shown: a restore of a core node or of a hosted node; a peer the node never settled with, on a network (test only). *Inference:* the refusals are the old settlement channel's sequence meeting an empty
database, since a channel's sequences never reset and the receiver refuses anything but the next
one (`spec/areas/settlement.md`, settlement channels); the refusals themselves give no reason. So
"the owner can continue elsewhere from the phrase" is, at this revision, *source* for identity and
keys, a *runtime observation* for the balances being read again, and **not shown** for paying
again.

## 4. One node, several independently controlled wallets?

**No, at this revision, from source.** A node is one owner's one wallet.

- **One owner.** Every session is the owner's (`sessions` has no user column:
  `schema.rs:100-107`); whoever posts the login proof is the owner (`setup.rs:146-148`); whoever
  can open the IPC socket is the owner (`spec/areas/rpc.md` "IPC socket"); a paired device is the
  owner's app (`rpc.md` "Paired devices"). No second principal exists in the schema or the RPC
  contract: *not found*.
- **One wallet address per asset,** `https://<name>/pay/<asset>`, never per person
  (`spec/areas/payments.md` "Wallet addresses"; `spec/decisions/one-address-per-asset.md`).
- **One balance per asset**: one pool `equity/owner` per ledger, whose sub-accounts attribute
  spending and hold no allocation of their own (`spec/areas/ledger.md` "The owner's group",
  "Each ledger has one pool of owner funds"; `spec/decisions/one-balance-per-asset.md`;
  `spec/decisions/owner-ledger.md`).
- **One identity:** every key in section 1 is one `NodeSecret` tree under one node key; there is
  no per-user branch (`paths.rs:113-173`).

What a node does offer to others, *source*, is delegation of the owner's money:

- **GNAP grants** let a client create incoming payments and quotes without the owner, and spend
  within limits the owner approved, from the owner's balance (`payments.md` "The owner's consent",
  "What a grant allows").
- **BTP tokens** let a client send over the node from a sub-account of the owner's pool
  (`spec/areas/connector.md`, "A token is bound to one ledger … and gets a sub-account under the
  owner's pool").

*Inference.* Both are the owner lending its wallet, not a wallet of the delegate's: the delegate
holds no key the node derives, all money is the owner's balance, and the owner approves and can
revoke. A node that "serves" several parties this way is one custodian with several instructed
parties, which is the opposite of independently controlled wallets.

*Source.* Dassie's model for many independently controlled wallets is many nodes, one per owner:
periphery nodes behind a front door, each with its own phrase and node key, named
`<node ID>.<domain>` (`payments.md` "The node's names"; `spec/areas/http.md` "Front doors"). The
front door holds no node key (row 27) and cannot sign for a node (`payments.md` "Signed
responses"). The other direction is foreseen too: "One owner's money can qualify many nodes"
(`spec/decisions/promotion-to-core.md`). So the question is answered without a run; what a run of
several periphery nodes under one front door can add is only what the front door *sees*
(`front-doors.md`), not whether the wallets are separate.

## 5. The custody answer by role, from the above

Each line is *inference* from sections 1–4; the source is theirs.

| Role | What the operator holds | Custody |
|---|---|---|
| Open Payments integrator (app talking to users' wallets) | its own client key and the grant tokens owners approved; no key of any node | none of the users' funds; can spend within owners' grant limits while they stand |
| Operator of its own node | its own node key, the full spending key for its own funds | its own funds only |
| Front door operator | its front-door key; no node key; reads every Open Payments request and answer it passes on, the STREAM secret of each incoming payment included (*source:* `spec/areas/http.md` "Front doors", "What it sees") | holds none of anyone's funds and cannot sign for a node or spend what a node holds. **Not harmless:** *source,* `spec/designs/periphery.md` §7 ("What clients that do not check trust"): for a paying client that does not check the node's signature, "a front door whose operator also sits on the payment's path could fulfill the payment's packets itself and keep them". An operator that runs both a front door and a core node on the path, as the demo's Kidgarten does, is in that position toward payments coming in to the nodes behind its door. Not run here |
| Host that runs someone else's node | that node's database, so the node's full spending key and owner access over the IPC socket | full custody in practice, whoever holds the phrase (*inference* from source; no hosted node was run); the phrase lets the owner set the same identity up elsewhere, not revoke the host (what one restore showed and did not show is in section 3); the host can also obtain the phrase through the wallet page it serves |
| Host that runs a market maker for someone else | the passphrase file itself | strictly more than a node host: the phrase, both realms |
| Hub sponsor | the escrow master key and its own funds in its node | its own funds; escrowed money moves only by validator quorum. *Source:* the sponsor's setup disables the escrow's master key last, and validators take an escrow only with the master key disabled, no regular key and the signer list exactly the rules' (`spec/areas/hubs.md`, "Setup and check"), so after founding that key signs nothing on the escrow. What else a sponsor can do to a running hub was not read |
| Hub validator | one escrow signer key and payout keys in its node | a signing share of others' escrowed money, never alone |

Nothing in the code at this revision lets a host run a node for someone else without holding
that node's spending key: *not found* (no remote signer, no key split, no hardware key, no
encrypted key with an external secret in `spec/areas/node.md`, `identity.md`,
`secrets-at-rest.md`; the decision rejects encryption at rest as "theatre").

## Open

- The custody and regulatory questions this raises are listed, as questions, in
  [`custody-questions.md`](custody-questions.md).
- A paired owner app would hold a device key with lasting owner access (row 25); the apps are not
  built, so its custody shape is not assessed.
