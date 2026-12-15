# Demo morning checklist

The start of the demo, from a cold machine to the script's 0:00, in order. The 8-minute path runs
from the **deck** (section 6); sections 1–5 are for the live path and for recording again. Run through twice on 14
December ([`evidence/s7-2-run-through.md`](evidence/s7-2-run-through.md)): the stack was up about
45 s after the network's start command, and the phone ready about 75 s after that. Allow
**15 minutes**. The script is [`demo-script.md`](demo-script.md).

Every shell below uses Node 26 (`. ~/.nvm/nvm.sh && nvm use 26`). Names used:

    DASSIE=<the built Dassie worktree with the three patches>   # step 0
    FLOW=<this repository>
    STATE=$HOME/dassie-dev/demo-$(date +%s)                     # new every start
    ORCH=$HOME/dassie-dev/demo-orch-state                       # keys for the harness, kept
    LOGS=$HOME/dassie-dev/demo-logs; mkdir -p "$LOGS"

## 0. Once, before the day (skip if done)

- [ ] **Dassie built with the patches** (about 10 minutes), as
      [`notes/running-the-dev-network.md`](notes/running-the-dev-network.md), "The demo network,
      from clean", steps 1–2:

          git -C <dassie checkout> worktree add --detach "$DASSIE" 610efe75602a6b7e6ecbf0b3de6605c39c51a8c5
          cd "$DASSIE" && git am "$FLOW"/patches/demo-scenario.patch "$FLOW"/patches/periphery-main-name.patch "$FLOW"/patches/front-door-consent-csp.patch
          pnpm install --frozen-lockfile && node --run build:wasm && cargo build --bin dassie \
            && cargo build --locked -p dassie-node --features testing --example fake_ledger

      Check: `ls target/debug/dassie target/debug/examples/fake_ledger` lists both (without the
      fake ledger the network silently starts `two-nodes`).
- [ ] **Harness keys:** `mkdir -p "$ORCH" && cd "$ORCH" && mkcert -cert-file cert.pem -key-file key.pem localhost 127.0.0.1 && openssl genpkey -algorithm ed25519 -out client-ed25519.pem`.
      Keep them out of git.
- [ ] **Harness compiled:** in `$FLOW/harness/orchestrator`, `mix deps.get && mix compile`.
- [ ] **Simulator trusts the dev CA:** `xcrun simctl keychain <device> add-root-cert "$(mkcert -CAROOT)/rootCA.pem"`.
- [ ] **D7's SDK cached:** run `elixir resolve.exs …` once (step 5 below) on any running network, so
      that on the day it answers in under a second.

## 1. Clean state

- [ ] Nothing of this project running: `pgrep -fl 'dassie|fake_ledger|phx.server|feed.ts|forward-443|tamper-door'`
      prints nothing. If it does, stop it with the *Reset* section below.
- [ ] Ports free: `lsof -nP -iTCP:443 -sTCP:LISTEN` and `lsof -nP -iTCP:4443 -sTCP:LISTEN` print
      nothing.
- [ ] **If port 443 is held:** look at what holds it (`lsof -nP -iTCP:443 -sTCP:LISTEN`). On this
      machine a Docker container of another project has held it before. **Do not stop another
      project's container**: that is its owner's call. Ask the owner; if 443 cannot be freed, a
      parent's quote fails with 401 and the live demo cannot run: present from the recording
      (*If the network will not start*, below).
- [ ] Safari on the Simulator: long-press the tabs button → **Close All Tabs** (earlier runs leave
      dozens).

## 2. Start, in this order (each in its own terminal tab)

1. **Network** (from `$DASSIE`):

       node --run dev -- --scenario kidgarten-demo --state-dir "$STATE" --port-offset 24000 \
         --no-proxy --headless --no-watch --dassie target/debug/dassie 2>&1 | tee "$LOGS/network.log"

   Check: the first `starting` line says **`starting kidgarten-demo from scratch`**, then
   `kidgarten-demo is running` (about 20 s).
2. **Port-443 forwarder:** `node "$FLOW"/harness/dev-443-forwarder/forward-443.ts "$DASSIE" 34300`.
   Check: `forwarder on 443 -> 127.0.0.1:34300`.
3. **Wait for ready** (from `$DASSIE`, `export DASSIE_DEV_STATE_DIR="$STATE"`):
   - `node --run cli -- d5 status`: **`peers: 5`** and **two** `Hub … 4 of 4 validators answering`
     lines (about 35 s after step 1).
   - `node --run cli -- d9 status` and `d10 status`: `…kidgarten.localhost/` first and
     `Relay … connected`.
4. **Feed** (from a scratch folder with `package.json` `{"type":"module"}` and `node_modules` linked
   to `$DASSIE/tests/e2e/node_modules`, as [`harness/network-view-feed/README.md`](harness/network-view-feed/README.md) says):

       cp "$FLOW"/harness/network-view-feed/{feed.ts,hop-naming.ts} . 
       node feed.ts "$STATE" "$LOGS/feed-$(date +%s).jsonl" ws://127.0.0.1:34200

   Check: `feeding … from d5,d6,d7,d8,d9,d10` and an `xrpl accounts:` line. A **new** feed file
   each start.
5. **Harness** (from `$FLOW/harness/orchestrator`, naming the same feed file):

       ORCH_DEMO=1 ORCH_STATE="$ORCH" ORCH_OFFSET=24000 ORCH_TODAY=2026-12-17 \
         ORCH_NV_RUN="Demo" ORCH_NV_LOG="$LOGS/run.jsonl" ORCH_NV_FEED=<the feed file> mix phx.server

   Check: `Access OrchestratorWeb.Endpoint at https://localhost:4443`.
6. **D7's dishonest door** (from `$FLOW/harness/s5-3-front-door`):

       MODE=body node tamper-door.ts "$STATE"/front-door/front-door.pem "$STATE"/front-door/front-door-key.pem "$STATE"/tls/ca.pem 34399 34300

   Check: `{"mode":"body","listening":34399,…}`. Then type into that terminal's history (font
   enlarged), without running them:

       node probe.ts "$STATE"/tls/ca.pem 34300 kidgarten.localhost plan-tamper.json
       node probe.ts "$STATE"/tls/ca.pem 34399 kidgarten.localhost plan-tamper.json
       elixir resolve.exs "$STATE"/tls/ca.pem 34399 https://uq3bwexkvghmmwsvwi5rc72cdf62hw3zczt5fmi.kidgarten.localhost/pay/xrp

## 3. The phone (Simulator, Safari)

The parents' wallet phrases are synthetic, from Dassie's public dev table; print them (from
`$DASSIE`):

    node --input-type=module -e 'const {identity,loadTable}=await import("./apps/dev/src/vanity.ts"); const t=loadTable(); for (const n of [9,10]) console.log("d"+n, identity(t,n-1).phrase)'

- [ ] **Tab: d9's wallet**, `https://localhost:29009/`. **Wait until the page has fully loaded
      (about 8 s)**, then tap the field and type d9's phrase. Check "20 of 20 words" before
      *Reconnect*; if the field dropped words, select all, delete, and type again.
- [ ] **Tab: d10's wallet**, `https://localhost:29010/`, the same way. Log in **now**, not during
      step 2 of the script: typing into a page still loading lost a run 1 min 50 s.
- [ ] For the optional third payer, **Tab: d8's wallet**, `https://localhost:29008/`, the same way.
- [ ] Before *Reconnect*, scroll to the word list and check it says **"20 of 20 words"**. On
      15 Dec the page took about 10 s to process a typed phrase and kept only "advi"; select all,
      delete, type again, wait, check. The newest tab is the **last** in the tab switcher; a wallet
      tab left from an earlier network refuses the phrase.
- [ ] **A wallet's login belongs to its tab:** a new tab on the same wallet asks for the phrase
      again. Switch to the logged-in tab; never open the wallet from a link into a new tab.
- [ ] **Tab: the app**, `https://localhost:4443/` last, left on its home: four collections, the
      trip at 0.00 of 600.00 USD.

## 4. The view (desktop browser window)

- [ ] Open `https://localhost:4443/view` **after** the harness is up (a page from an earlier start
      shows nothing of the new one). Check: `LIVE · Demo`, "topology: 10 nodes, 14 lines".

## 5. During the script

- Scroll before tapping *Open the approval page*: right after *Review and pay* it sits under
  Safari's toolbar.
- Let a page settle before the next tap; a tap during a page change is dropped.
- **Always open the approval page** (or, after approving, tap the wallet's *Back to localhost:4443*):
  that is what brings the approval back to the app. Approving in the wallet alone left a payment
  waiting until the Back link was tapped.
- The waiting page moves on by itself in Safari; if not, use the wallet's *Back to localhost:4443*.
- In the D10 fundraiser only **o-d10-01** (d10) can be paid; the other pledges have no payer node.
- The view's catch-up was checked on 15 Dec (`evidence/s15dec-tests.md`): a reload or a reopened
  tab during a payment is safe to do on stage. To check a page yourself, paste
  `evidence/s15dec-capture/catchup-check.js` in its console.
- **D9/F2 (d5 stopped) is a recorded module**, not run live: it stalls a payment for about 5
  minutes and needs a hand-typed restart (`harness/s6-1-recovery/respawn.ts` with d5's saved
  `ps -E -ww` line, minus its `PID TTY TIME` prefix). The deck plays the 15 Dec recording with the
  stall cut (section 6).
- Expected on the day (both rehearsal runs): f02 quote 25.252525253 USD, paid in about 18 s;
  f03 quote 50.509192259 XRP, paid in about 27 s, about a quarter of a percent over the test rate.
  Never a cross-asset payment above 25 USD.

- [ ] **The chain live (not in the 8-minute path, which plays it from the deck):** start the
      harness with `ORCH_CHAIN=1` (home shows six collections) and log in the d8, d9 and d10
      wallets. See the appendix's *Optional extension: the chain* in [`demo-script.md`](demo-script.md).

## 6. The deck (the 8-minute path, and the modules on the live path)

- [ ] `node presentation/serve.ts` from this repository (Node 26), then open
      `http://localhost:8765/presentation/` in a desktop browser window, full screen (F).
- [ ] `node presentation/check-scenes.mjs` prints five scenes with digests `3f5cfd3d` (D2),
      `0545429b` (D4), `63239ac3` (D10), `6beabd6a` (chain), `462dbf74` (D9/F2).
- [ ] Click through once: each scene slide shows the phone and the view; module slides open at 2×
      and carry the yellow "recording of an earlier run" badge. Press 2 on D2 and D4.
- [ ] Keys: **S** skips a module, **C** jumps to the close, **1/2/4** speed, Space play/pause.
- [ ] A timer the presenter can see, started at the title slide: the skip rule reads it (latest
      starts: D10 3:50, chain 4:55, D9/F2 5:55; the close by 7:20).
- The module videos are in git (`evidence/demo-v2/*-phone.mp4`, 4.9 MB in all); the full-size
  recordings are not ([`evidence/demo-v2-recordings.md`](evidence/demo-v2-recordings.md)).
- To record a module again: one clean network per module as sections 1–5, the view log from
  `ORCH_NV_LOG`, the phone with `xcrun simctl io <device> recordVideo --codec=h264` (stop with
  Ctrl-C), re-encoded with `ffmpeg -vf "fps=10,scale=360:-2" -c:v libx264 -crf 30`; then
  calibrate `t0` and the scene ranges in `presentation/scenes.js` as the evidence file says.

## Reset (between rehearsals, or after a failure)

    kill -TERM "$(cat "$STATE/dev.pid")"           # the network; wait 15 s
    pkill -f forward-443.ts; pkill -f tamper-door.ts; pkill -f 'feed.ts'   # or Ctrl-C in each tab
    # the harness: Ctrl-C twice in its tab
    pgrep -fl 'dassie|fake_ledger|phx.server|feed.ts|forward-443|tamper-door'   # must print nothing

Then section 1 (close the Safari tabs), and section 2 with a **new `$STATE`** and a new feed file.

## If the network will not start

Present from the **deck** (section 6): it is the 8-minute path itself
([`presentation/README.md`](presentation/README.md)). Its D2 and D4 slides replay run 2 with the
phone and the view in step; the three modules replay the 15 Dec recordings. Or, by hand, from the recording and the recorded view, nothing else running:
[`evidence/s7-2-capture/run2-phone.mp4`](evidence/s7-2-capture/run2-phone.mp4) (the phone, run 2)
beside `network-view/index.html?log=…` with
[`evidence/s7-2-capture/run2-view.jsonl`](evidence/s7-2-capture/run2-view.jsonl) (the same run on
the view), and the stills in [`evidence/s7-2-capture/`](evidence/s7-2-capture/). The script's own
table *If something goes wrong* covers the rest.
