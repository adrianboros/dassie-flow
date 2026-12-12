# A loopback-only port-443 forwarder for the demo's front door

`forward-443.ts` lets a browser and the nodes reach the demo network's front door names
(`<node ID>.kidgarten.localhost`) on the default HTTPS port, without Dassie's dev proxy.

Labels: *source* (Dassie `610efe75` with the patches in `../../patches/`, paths relative to
Dassie's repository), *runtime observation* (`../../evidence/s4-3-gate.md`), *design choice*.

## Why it exists

- *Source:* the scenario's front door answers its names on the default port only, while it listens
  on `127.0.0.1:<10300 + port offset>` (`apps/dev/src/front_door.ts`; `notes/demo-network.md`).
- *Source:* a parent's periphery node, with `periphery-main-name.patch`, signs as a client under
  its front door name, so the receiving node fetches its key set at
  `https://<node ID>.kidgarten.localhost/…` on port 443. Without something on 443 that reaches the
  front door, a periphery payer's quote fails (`../../evidence/s4-2b-periphery-names.md`).
- *Runtime observation:* Dassie's dev proxy cannot bind `127.0.0.1:443` unprivileged on macOS. A
  listener on the wildcard address on 443 can.

## What it does, and what it does not

- Binds `[::]:443` (and so IPv4 too), takes **loopback clients only**, reads the TLS ClientHello's
  server name with Dassie's own `readHello` (`apps/dev/src/proxy.ts`), and passes a connection whose
  name ends in `.kidgarten.localhost` to `127.0.0.1:<front door port>`. Every other connection is
  closed. It never terminates TLS: the bytes pass through unchanged, so the front door's own
  certificate (from the dev CA) is what the client sees.
- Logs one line per connection (`pass` or `drop`, the name, the client address) with UTC times.
- *Design choice:* a dev tool only. It holds no key and no certificate, and changes nothing in
  Dassie.

## Use

Port 443 must be free. *Runtime observation:* on the machine these runs used, a Docker container
of another project has held 443 before; check with `lsof -nP -iTCP:443 -sTCP:LISTEN` and free it
yourself if it is yours to stop. Then, with Node 26:

    node harness/dev-443-forwarder/forward-443.ts <dassie checkout> <10300 + offset>
    # e.g. offset 24000:
    node harness/dev-443-forwarder/forward-443.ts ../dassie 34300

Stop it with Ctrl-C or `kill -TERM <pid>`. The full clean start of the demo is in
`../../notes/running-the-dev-network.md`, "The demo network, from clean".
