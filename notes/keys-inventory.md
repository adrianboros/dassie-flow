# Keys and secrets of a Dassie node

Dassie revision: `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` · Reading only; nothing was built or run.

One row per key or secret a node uses: what it is, how it is made, where it lives while the
node runs, and the file that shows it. Paths are relative to the Dassie checkout; `spec/…` is
Dassie's own spec. A row is a fact, not a judgment.

**Labels.** *Source* means a statement of Dassie's spec or code at the revision above, with the
path (and line or heading). *Inference* means a conclusion drawn from source and says so. There
are no runtime observations here: none of this was run. *Not found* means the revision does
not show it in the files read. Where a row is *inference*, the reasoning is in the cell.

## How to read the chain

Source (`spec/areas/identity.md`, "Derivation chain"; `crates/dassie-identity/src/lib.rs:4-12`):

```text
phrase secret (128 bit, random) ──HKDF-SHA256(salt "dassie phrase", info = realm)──▶ master seed (64 B)
master seed ──HMAC-SHA256("node")──▶ node key (Ed25519 seed, 32 B)
node key ──HMAC-SHA256 over each path segment──▶ every secret at node/…
```

A path `a/b/c` is `HMAC(HMAC(HMAC(seed, "a"), "b"), "c")` (`crates/dassie-identity/src/seed.rs:3-10, 80-98`).
Nothing but the node key hangs off the master seed directly (`spec/areas/identity.md`, "Seed paths").
The node never holds the master seed or the phrase after setup (`spec/areas/identity.md`,
"Seed paths", last paragraph before "Users of the tree"). The node ID is public and is not a row:
it is the first 24 bytes of a SHA-256 over the Ed25519 and SLH-DSA public keys
(`spec/areas/identity.md`, "Node ID").

"Frozen" is the code's own flag (`NodeSecret::is_frozen`, `crates/dassie-identity/src/paths.rs:186-199`):
the path may never change because something outside a release depends on it.

## Table 1: what derives from the passphrase

| # | Name | How it is derived | Frozen | Where it lives at runtime | Source |
|---|---|---|---|---|---|
| 1 | **Phrase secret** (the 128 secret bits inside the 20 words) | Drawn from the OS CSPRNG when a phrase is made; 20 words = kind (6 bits), creation hour (20), secret (128), six Reed–Solomon check words | yes (layout is a compatibility surface) | **Owner:** on paper or metal. **Owner's browser:** typed into the wallet page at setup and login; read by the WASM identity module. **Node host (optional):** a file the owner names for `dassie setup --passphrase-file` and for the market maker. **Node process:** not found; the node is never sent the phrase | `spec/decisions/phrase-format.md` "Decision"; `spec/areas/identity.md` "Derivation chain"; `spec/decisions/headless-setup.md` "Accepted"; `spec/areas/node.md` "The `dassie` command" (`dassie setup`) |
| 2 | **Master seed** (64 B) | HKDF-SHA256, key material = the phrase secret, salt = `dassie phrase`, info = realm (`test` or `live`) | yes | **Owner's browser** during setup and login (WASM memory). **`dassie setup` / market maker process** while deriving, then wiped. **Node process / disk:** not found by design | `crates/dassie-identity/src/phrase.rs:67` (`SEED_SALT`), `:458-480` (`master_seed`); `crates/dassie-identity/src/seed.rs:22-30`; `spec/areas/identity.md` "Derivation chain"; `crates/dassie-cli/src/passphrase.rs:20-71` (file read once, text zeroized) |
| 3 | **Node key** (Ed25519 seed, 32 B; public key signs link states, peer messages, snapshots, Open Payments responses) | HMAC-SHA256(master seed, `"node"`) | yes (everything below depends on it) | **Node disk:** table `node_key`, column `private_key`, raw 32-byte seed, plaintext. **Node process:** held as `NodeKey` (wipes on drop). **Owner's browser:** derived at setup and again at every login (`deriveCredentials` derives the node key, then the proof from it); sent as hex only in `POST /api/setup`, never at login; never stored by the wallet (no storage use found). **Backups:** inside any copy of the database | `crates/dassie-identity/src/seed.rs:48-55`; `crates/dassie-node/src/store/schema.rs:79-83`, `:843-857` (`SECRET_COLUMNS`); `crates/dassie-node/src/store/mod.rs:378-415` (`node_key`, `set_node_key_once`); `apps/wallet/src/auth.ts:39-77`; `crates/dassie-node-core/src/setup.rs:79-140`; `spec/areas/node.md` "Secrets at rest"; `spec/decisions/secrets-at-rest.md` |
| 4 | **SLH-DSA seeds** `SK.seed`, `SK.prf`, `PK.seed` (16 B each; make the SLH-DSA-SHA2-128s key the node ID commits to; signs nothing yet) | First 16 bytes of the secrets at `node/slh-dsa-sha2-128s/sk-seed`, `…/sk-prf`, `…/pk-seed` | yes | **Node process:** derived once when the node gets its key and kept with it as `IdentityKey`. **Node disk:** not found as a column; *inference:* re-derived from row 3 at start, since `schema.rs` lists no column for them. The key also rides in the QUIC certificate as a public extension | `crates/dassie-identity/src/paths.rs:63-84, 132-136, 216`; `crates/dassie-identity/src/slh_dsa.rs:146-148`; `spec/areas/identity.md` "Node key" (third paragraph), "Seed paths"; `spec/decisions/post-quantum-node-id.md` |
| 5 | **Login secret / proof** (32 B) | `node/login` | no | **Owner's browser:** derived from the phrase at login (and at setup), sent as hex in `POST /api/login`. **Node process:** derived from row 3 on demand and compared in constant time. **Node disk:** not found | `crates/dassie-identity/src/paths.rs:114, 206, 262-266`; `crates/dassie-node-core/src/setup.rs:146-147`; `apps/wallet/src/auth.ts:66-77`; `spec/areas/http.md` "Login and logout" |
| 6 | **XRP Ledger account entropy** (one per network ID and index) → the node's XRPL account (holds funds) | `node/xrpl/<network>/account/<index>` (network: 0 mainnet, 1 testnet; first index 0); the account wallet takes the first 16 bytes as an Ed25519 family seed, private key = first half of SHA-512 of that seed | yes | **Node process:** derived from row 3 when the account scheme is created, held in `XrplAccount`. **Node disk:** the schema holds no column for it; the secret-column list does not name one (*inference:* re-derived at each start). **Market maker process:** derived from the passphrase file's key and held in memory only. **Browser:** not found | `crates/dassie-identity/src/paths.rs:162-172, 229-236, 268-274`; `crates/dassie-xrpl/src/keys.rs:244-269`; `crates/dassie-node/src/engine/core/schemes.rs:522-531, 585-600`; `crates/dassie-cli/src/market_maker/config.rs:461`; `spec/areas/xrpl.md` "The wallet"; `spec/areas/node.md` "The `dassie` command" (market maker) |
| 7 | **Open Payments client key** (Ed25519; signs the node's own requests to other wallets; published as `jwks.json`) | `node/open-payments-client` | yes | **Node process:** derived from row 3 (`ClientKey::derive`); the public half is served. **Node disk:** not found | `crates/dassie-node/src/open_payments/keys.rs:35-62`; `spec/areas/payments.md` "Wallet addresses" (line 17) |
| 8 | **STREAM receiver secret** (32 B, one per ledger ID) | `node/stream-server/<ledger ID>` | yes | **Node process:** passed to the STREAM server as `ServerConfig.secret`; per-connection shared secrets derive from it (row 22). **Node disk:** the secret itself, not found | `crates/dassie-node/src/engine/core/packets.rs:55-80`; `crates/dassie-identity/src/paths.rs:119-125`; `crates/dassie-stream/src/token.rs:91-97` |
| 9 | **QUIC stateless-reset key**, UDP endpoint and tunnel endpoint (2 keys) | `node/quic/stateless-reset`, `node/quic/tunnel-stateless-reset` | no | **Node process** (QUIC endpoint config). **Node disk:** not found | `crates/dassie-identity/src/paths.rs:126-128, 209-212`; `crates/dassie-node/src/quic/mod.rs:1622-1640` |
| 10 | **QUIC connection-ID key**, UDP endpoint and tunnel endpoint (2 keys) | `node/quic/connection-ids`, `node/quic/tunnel-connection-ids` | no | **Node process.** **Node disk:** not found | `crates/dassie-identity/src/paths.rs:129-131, 213-214`; `crates/dassie-node/src/quic/mod.rs:1622-1640, 1754` |
| 11 | **Route key** (ranks first hops so peers cannot tell which a node keeps) | `node/routing` | no | **Node process.** **Node disk:** not found | `crates/dassie-identity/src/paths.rs:137-140, 215`; `crates/dassie-peer/src/routing.rs:39-47` |
| 12 | **Hub validator consensus key** (Ed25519) | `node/hub/<network ID>/nonce/<nonce>/consensus` | yes | **Node process:** derived when a hub driver starts (`ValidatorKeys::derive`). **Node disk:** not found as a column; hub state tables hold consensus state, not named as holding keys | `crates/dassie-identity/src/paths.rs:86-109, 141-154, 217-228`; `crates/dassie-hub/src/escrow/keys.rs:25-60`; `crates/dassie-node/src/hub/driver.rs:270` |
| 13 | **Hub validator escrow key** (XRPL wallet on the escrow's signer list) | `node/hub/<network ID>/nonce/<nonce>/escrow` | yes | **Node process**, as row 12 | `crates/dassie-hub/src/escrow/keys.rs:38-44`; `crates/dassie-identity/src/paths.rs:92` |
| 14 | **Hub validator payout key** (BIP 32 master; a child per payout set signs payouts) | `node/hub/<network ID>/nonce/<nonce>/payout` | yes | **Node process**, as row 12 | `crates/dassie-hub/src/escrow/keys.rs:42-45`; `crates/dassie-hub/src/escrow/payout.rs:205-222`; `crates/dassie-identity/src/paths.rs:94` |
| 15 | **Hub escrow master key** (the sponsor's key of the escrow account itself) | `node/hub/<network ID>/nonce/<nonce>/escrow-master` | yes | **Node process** of the sponsor | `crates/dassie-hub/src/escrow/keys.rs:83-91`; `crates/dassie-node/src/hub/sponsor/escrow.rs:77`; `crates/dassie-node/src/hub/sponsor/mod.rs:215`; `crates/dassie-identity/src/paths.rs:96` |
| 16 | **Hub member account key** (one per hub, so a member's accounts are not linked) | `node/hub/member/<hub ID>/account` | yes | **Node process** (`member_key`) | `crates/dassie-hub/src/member/mod.rs:127-141`; `crates/dassie-node/src/engine/core/schemes.rs:493`; `crates/dassie-identity/src/paths.rs:155-161` |

Notes on Table 1:

- Rows 4 to 16 are all of `NodeSecret`'s variants (`crates/dassie-identity/src/paths.rs:113-173`):
  login, Open Payments client, STREAM receiver, QUIC (two kinds × two endpoints), SLH-DSA (three
  seeds), route, hub (four keys), hub member, XRPL account. *Source:* "no other crate writes a
  path" (`spec/areas/identity.md`, "Seed paths"). *Inference:* since the variants are the only
  way to derive below the node key, the table is complete for passphrase-derived secrets of the
  node; a secret derived outside `NodeSecret` would have to call `fold` or the HMAC tree directly
  and none was found in the callers grepped (`NodeSecret::`, `.secret(`, `xrpl_account_entropy`).
- *Source:* a node holding only its node key derives the same `node/…` secrets the browser
  derives from the phrase (`spec/areas/identity.md`, "Derivation chain", third paragraph;
  `crates/dassie-identity/src/seed.rs:100-112` test).
- *Source:* the node key also serves as the node's QUIC TLS identity: the QUIC certificate is
  built from the node key's PKCS#8 form (`crates/dassie-node/src/quic/keys.rs:85-100`).

## Table 2: other secrets a node uses (not derived from the passphrase)

| # | Name | How it is made | Where it lives at runtime | Source |
|---|---|---|---|---|
| 17 | **Setup token** (32 B; whoever holds the setup URL can claim an uninitialized node) | Random, drawn by the node | **Node disk:** table `setup_token`, plaintext, until setup completes; deleted in the same write that stores the node key. **Owner:** in the setup URL (`dassie setup-url`, or the wallet's setup page); never logged. **`dassie setup`:** read over the IPC socket | `crates/dassie-node-core/src/setup.rs:29-71`; `crates/dassie-node/src/store/schema.rs:116-118`; `crates/dassie-node/src/store/mod.rs:397-420`; `spec/areas/http.md` "Setup" |
| 18 | **Session token** (32 B; the owner's cookie `__Host-Dassie-Session`) | Random, drawn by the node at login or setup | **Owner's browser:** cookie (`HttpOnly`, `Secure`, `SameSite=Strict`). **Node disk:** only its SHA-256 as the session ID (table `sessions`, column `id`). **Desktop app:** the web engine keeps the cookie in the app's data directory | `crates/dassie-node-core/src/session.rs:36-62`; `crates/dassie-node/src/store/schema.rs:100-107` (table), `:846`; `spec/areas/http.md` "Sessions"; `spec/areas/desktop.md` "Private files" |
| 19 | **TLS private key** (ECDSA P-256) of the HTTPS listener | Generated with `rcgen` from the OS RNG: self-signed certificate at first start, or a fresh key per ACME order | **Node disk:** table `tls_certificate`, column `key_pem`, plaintext. **Node process:** loaded for the HTTPS listener | `crates/dassie-node/src/tls.rs:183-199`; `crates/dassie-node/src/acme.rs:324-326`; `crates/dassie-node/src/store/schema.rs:85-91`; `store/mod.rs:473` (`INSERT OR REPLACE INTO tls_certificate`); `spec/areas/node.md` "Time and randomness" and "Secrets at rest" |
| 20 | **ACME account credentials** | Created at the first ACME order with the directory | **Node disk:** table `acme_account`, column `credentials`, plaintext JSON | `crates/dassie-node/src/acme.rs:230-263`; `crates/dassie-node/src/store/mod.rs:481-500`; `crates/dassie-node/src/store/schema.rs:93-98`, `:845` |
| 21 | **BTP tokens** (let a client connect to the node's BTP server) | Created over RPC (`rpc/ledger.rs`); the plaintext secret is returned to the owner once | **Node disk:** only the hash (table `btp_tokens`, `token_hash`). **Owner:** sees the secret once, in the wallet. Where the node draws the random bytes: not found in the files read | `crates/dassie-node/src/rpc/ledger.rs:226` (`btp_url(node, &created.secret)`); `crates/dassie-node/src/store/schema.rs:203-208`, `:847`; `spec/areas/wallet.md` "Pages" (BTP token bullet); `spec/decisions/secrets-at-rest.md` |
| 22 | **Open Payments grant secrets**: GNAP access tokens, continue tokens, interaction secrets | Random 32 B, `random_bytes::<32>`, base64url text | **Node disk:** access and continue tokens as SHA-256 hashes (`gnap_tokens.token_hash`, `gnap_grants.continue_token_hash`); `gnap_grants.interaction` is on the secret list; how it is stored (hashed or plain): not found in the files read. **Client app:** holds the plaintext token | `crates/dassie-node/src/open_payments/auth.rs:221-238`; `crates/dassie-node/src/store/schema.rs:462-495`, `:848-851`; `spec/decisions/secrets-at-rest.md` |
| 23 | **STREAM shared secrets** (32 B, per incoming payment, quote and outgoing payment) | For receiving: `HMAC` of the receiver secret (row 8) and a per-connection token, so the same on every read | **Node disk:** plaintext columns `incoming_payments.shared_secret`, `quotes.shared_secret`, `outgoing_payments.shared_secret`. **Payer:** gets it with the payment's credentials | `crates/dassie-stream/src/token.rs:91-97`; `crates/dassie-node/src/store/schema.rs:437, 506, 536`, `:847-852`; `spec/areas/node.md` "Secrets at rest" (STREAM shared secrets stored as they are) |
| 24 | **Pairing secret** (owner-app pairing code) | Random, drawn when `dassie pair` or the wallet starts a pairing | **Node process only**, in memory, five minutes, claimed once; a restart forgets it. **Owner's phone/app:** shown as a code or QR | `crates/dassie-node/src/node/devices.rs:131-145`; `spec/decisions/device-pairing.md` "Decision" |
| 25 | **Device key** (an owner app's own Ed25519 key) | Made by the app itself | **App:** the key. **Node disk:** only its node ID, in table `devices` (the key is public). The owner apps are not built | `crates/dassie-node/src/store/schema.rs:66-67, 109-114`; `spec/areas/rpc.md` "Paired devices"; `spec/areas/desktop.md` (intro: apps "not built") |
| 26 | **Name-registration salt** (32 B; with the name it opens a sealed commitment) | Not read: how it is drawn is not found in the files read | **Node disk:** table `name_registrations`, column `salt` | `crates/dassie-node/src/store/schema.rs:413, 856-857` |
| 27 | **Front-door key** (a front door's own Ed25519 key, a separate program) | Random from the OS (`getrandom`) at first start, written as a PKCS#8 PEM file | **Front door's host:** a file at the path the front door is given. Not a node secret | `crates/dassie-node/src/front_door/key.rs:55-72`; `crates/dassie-cli/src/front_door.rs:117` |
| 28 | **Passphrase file** (headless setup and market maker) | Written by the owner | **Node's host:** a file the owner protects. Each reader reads it bounded and wipes its copy in memory once the key is derived; the file itself stays where the owner put it. `dassie setup` needs it once; the market maker's config names it and reads it at each start, so a market maker's host keeps the phrase for as long as the market maker runs | `crates/dassie-cli/src/passphrase.rs:20-71, 112-126`; `crates/dassie-cli/src/market_maker/config.rs:448-463`; `spec/areas/node.md` "The `dassie` command" (`dassie market-maker`: "Its config names the node's passphrase file, which only it and `dassie setup` read"); `spec/decisions/headless-setup.md` "Decision", "Accepted" |

Not rows, for completeness (*source*): ACME challenge tokens and the pairing secret are not kept
on disk (`spec/areas/node.md`, line 122); the release key, snapshot keys and Open Payments client
keys of other parties are public verification keys (`spec/areas/identity.md`, "Node key", the
weak-key paragraph); the owner's JWKS public key is public.

## Table 3: what a backup contains and how it is restored

The spec names the phrase "the owner's only backup" (`spec/decisions/phrase-format.md`, "Facts",
first bullet). The node's data directory is the other thing a person can copy
(`apps/website/docs/node/backup/index.html`). Dassie has no backup command: *not found* in
`crates/dassie-cli/src/` (commands: `client`, `founding`, `front_door`, `hub`, `init`,
`market_maker`, `setup`, `status`, `update`, in `crates/dassie-cli/src/`).

| # | Item | What it contains / what the code does | Source |
|---|---|---|---|
| B1 | **The phrase** (paper or metal) | Phrase secret → master seed → every row of Table 1. Brings back the same node ID, the same XRPL accounts, the same hub keys and Open Payments key, and nothing else | `spec/decisions/phrase-format.md` "Facts"; `apps/website/docs/node/backup/index.html` ("The new node has") |
| B2 | **The data directory** (a copy made by stopping the node and copying the directory; `/var/lib/dassie` on a server install, `~/.local/share/dassie` for the desktop app) | `dassie.sqlite3` with `-wal` and `-shm` beside it; `dassie.lock`; `dassie.sqlite3.pre-migration` and `.rolled-back` if present. The database holds rows 3, 17 (until setup), 18 (hashes), 19, 20, 21 to 23 (hashes or plaintext as in Tables 1 to 2), 25, 26, plus books, peerings, payments, settings, grants, paired devices. Directory 0700, database 0600 | `crates/dassie-node/src/store/mod.rs:89, 631-633, 672-689`; `spec/areas/node.md` "Database" and "Secrets at rest"; `apps/website/docs/node/backup/index.html` ("The data directory", "The data holds the node key", "Make a backup") |
| B3 | **The copy before a migration** (`dassie.sqlite3.pre-migration`) | A consistent copy (`VACUUM INTO`) made before an existing database migrates, so it holds the node key too; mode 0600 | `spec/areas/node.md` "Database" ("The copy before a migration"), "Secrets at rest" |
| B4 | **The event log**, if enabled | `DASSIE_EVENT_LOG` with a relative path lives in the state directory, so a backup of it carries it; mode kept to the node's user | `spec/areas/node.md` ("An owner who chooses to record…"); `apps/website/docs/node/backup/index.html` |
| B5 | **Environment drop-ins** | Not in the data: `DASSIE_RELAY`, `DASSIE_UPLINKS` etc. live in `/etc/systemd/system/dassie.service.d/` | `apps/website/docs/node/backup/index.html` ("Move a node with its data", last paragraph) |
| B6 | **Sessions and a session cookie** | Hashes only on disk, so a database copy gives no one a session; the owner's cookie is in the browser, not in any backup | `spec/areas/http.md` "Sessions"; `spec/areas/desktop.md` "Private files" |

### Restore steps as the code runs them

| # | Case | Steps | Source |
|---|---|---|---|
| R1 | **From the phrase alone** (data lost) | 1. Install; the new node has no `node_key` and holds a fresh setup token. 2. The owner enters the phrase in the wallet's setup page (`/setup/<token>`), or runs `dassie setup --passphrase-file`. 3. The phrase is read (words by first four letters; up to 2 wrong or 5 unreadable words restored, only after the owner confirms; kind and realm checked; creation time checked against the clock). 4. The master seed and node key are derived. 5. The node key is posted with the setup token to `POST /api/setup`. 6. The node checks the token (constant time) and the key's form, then stores the key once, sets the realm and deletes the setup token in one transaction, and opens a session. 7. Identity-dependent services start. The new node has the old node ID and accounts, and empty books, no peerings, no settings, no paired devices; ledgers, hubs and hostname are added again (`dassie init --hostname`; `dassie setup` adds hubs, on the testnet the XRP hub by default) | `crates/dassie-node-core/src/setup.rs:135-143`; `crates/dassie-node/src/store/mod.rs:397-420`; `apps/wallet/src/auth.ts:57-64`; `crates/dassie-cli/src/passphrase.rs:55-71`; `spec/areas/http.md` "Setup"; `spec/areas/identity.md` "Derivation chain"; `spec/decisions/headless-setup.md` "Decision"; `apps/website/docs/node/backup/index.html` ("Start again from your phrase") |
| R2 | **From a data copy, same host or a new one** | 1. Stop the node and its sockets and the update timer. 2. Remove the empty data directory the install made and unpack the copy. 3. Start the service. At start the store opens the database under its lock, checks the application ID, copies it to `.pre-migration` and migrates if the schema is older, and refuses a database newer than the release. 4. The node loads its key from `node_key` and runs. 5. The books are the copy's: peers' and hubs' view may be newer, so settlements may be asked again and peers may end peerings. Never run two copies | `spec/areas/node.md` "Database" ("One node per data directory", "Migrations", "The copy before a migration"); `crates/dassie-node/src/store/mod.rs:378-390`; `apps/website/docs/node/backup/index.html` ("Make a backup", "Move a node with its data") |
| R3 | **Rollback of an update** | The updater moves the database aside as `dassie.sqlite3.rolling-back`, puts `dassie.sqlite3.pre-migration` in, then renames the moved database `.rolled-back`. A node that finds `.rolling-back` without `dassie.sqlite3` refuses to start, so it never starts afresh with another identity | `spec/areas/node.md` "Database" ("No new database while a rollback is half way"); `spec/areas/release.md` ("Only when it must…") |
| R4 | **A phrase from the old BIP-39 format** | Refused by the wallet, `dassie setup` and the reader; those nodes cannot be restored | `spec/areas/identity.md` "Derivation chain" (BIP-39 refused); `apps/website/docs/node/backup/index.html` ("Start again from your phrase") |
| R5 | **Restore into the other realm** | A phrase of the other realm is refused at setup and login; a node set up in one realm refuses the other's phrase | `spec/decisions/phrase-format.md` "Reading a phrase", step 4; `spec/areas/wallet.md` "Key derivation" |

## Facts worth stating plainly

All *source* unless marked.

- Two sets of secrets can reach a node's funds: the phrase (all of Table 1), and the database's
  `node_key.private_key` (row 3), from which rows 4 to 16 derive again. The master seed is not
  in the database. (`spec/areas/identity.md` "Seed paths"; `crates/dassie-node/src/store/schema.rs:79-83`.)
- The node key is stored plaintext on purpose; the XRPL accounts' entropy is "plaintext" in the
  decision's words, but no column for it was found: *inference*, derived at runtime. The decision
  says "The node key and the XRP Ledger accounts' entropy stay in plaintext"
  (`spec/decisions/secrets-at-rest.md`, "Decision"). `spec/areas/node.md` ("Secrets at rest",
  line 130) lists the node key, the TLS key, the ACME credentials, the setup token and STREAM
  shared secrets as stored as they are.
- A phrase made by the wallet is made in the browser, by the browser's clock, and shown with a
  date (`spec/areas/wallet.md` "Key derivation"; `spec/decisions/phrase-format.md`).
- The wallet does not store the phrase, the node key or the proof: *source*, "never stored, in
  the URL or anywhere else" (`spec/areas/wallet.md` "Key derivation", last bullet). Its only
  browser storage found is the theme (`apps/wallet/src/main.tsx:12`,
  `packages/ui/src/theme/ThemeToggle.tsx:23`). *Inference:* the key bytes live in JavaScript
  memory for as long as the page keeps the `Credentials` object; this was not run.
- The desktop app serves the wallet from the node's own loopback origin, so the passphrase is
  typed only into a page the node serves (`spec/areas/desktop.md` "The window").
- A signed or independent frontend, so the wallet need not trust the node that serves it with
  the passphrase, is future work (`spec/decisions/secrets-at-rest.md`, last line).

## Not found

- Where the BTP token's random bytes are drawn (row 21) and how `gnap_grants.interaction` is
  stored (row 22).
- How the name-registration salt is drawn (row 26).
- Any dedicated backup or export command (Table 3).
- A hub key stored on disk (rows 12 to 16): none in the secret-column list; hub state tables are
  consensus state.
