# front_door_log.ts

Runs Dassie's `periphery` scenario with a front door, as step 1 of `tests/e2e/front_door_test.ts`
does, and prints the front door's own log, the node log lines that mention the relay or the front
door's domain, and what a client gets by asking the front door for the node's name. Used in
`evidence/s2-2-front-door.md`. It is not part of Dassie and changes nothing in it.

Run from a scratch directory (outside both repositories) holding: this file, a `package.json` with
`{"type": "module"}`, and a symlink `node_modules` to `dassie/tests/e2e/node_modules`; the e2e build
must exist (`node --run build:wallet && node --run build:e2e` in `dassie/`).

    . ~/.nvm/nvm.sh && nvm use 26 --silent
    DASSIE_BIN=<dassie>/target/e2e/dassie DASSIE_LOG=debug node front_door_log.ts

Its ports are those of the end-to-end test (front door 18870, offset 14600), so do not run it with
that test.
