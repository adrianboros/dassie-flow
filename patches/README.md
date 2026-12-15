# Patches

Changes to Dassie, exported from a local branch with `git format-patch`. Each patch states the
Dassie commit it applies to and how to apply it.

| Patch | Applies to | What |
|---|---|---|
| [`demo-scenario.patch`](demo-scenario.patch) | Dassie `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5` | the `kidgarten-demo` dev scenario and its own front door, and a per-node override of what a scenario mints (`mint.byNode`), used to mint the Kidgarten node 500 DSUSD against the others' 100; see `../notes/demo-network.md` |
| [`periphery-main-name.patch`](periphery-main-name.patch) | `demo-scenario.patch` applied on `610efe75` | a debug-build-only switch, `DASSIE_DEV_MAIN_PUBLIC_NAME=1`, that makes a periphery node's first added name (its name at the scenario's front door) its main name, so it signs as a client there and not at `dassiepay.net`; the scenario sets it for periphery nodes behind its front door. See `../evidence/s4-2b-periphery-names.md` |
| [`front-door-consent-csp.patch`](front-door-consent-csp.patch) | Dassie `610efe75` alone, or after the two above | the front door's consent page names its own origin in `connect-src` beside `'self'`, so its status checks are not refused in Safari, where `'self'` matches nothing in a sandboxed page. Independent of the demo; an upstream fix candidate. See `../evidence/s4-2b-periphery-names.md` |
| [`client-refusal-reason.patch`](client-refusal-reason.patch) | Dassie `610efe75` alone | a refusal from another wallet says why: the node passes on the other wallet's error code and description, cleaned and bounded, instead of the status alone. Not needed for the demo; upstream as pull request [justmoon/dassie#874](https://github.com/justmoon/dassie/pull/874), for issue [#873](https://github.com/justmoon/dassie/issues/873) |

Apply the first two, in order, on a local branch of Dassie at the pin:
`git switch -c demo 610efe75 && git am ../dassie-flow/patches/demo-scenario.patch ../dassie-flow/patches/periphery-main-name.patch`,
and `front-door-consent-csp.patch` after them for a waiting page that moves on by itself in Safari.

A periphery payer also needs the front door's names on port 443: on macOS, without privileges, use
the loopback-only forwarder in [`../harness/dev-443-forwarder/`](../harness/dev-443-forwarder/).
The full clean start of the demo network is in `../notes/running-the-dev-network.md`, "The demo
network, from clean"; the review of the two patches is in `../evidence/s4-3-gate.md`.
