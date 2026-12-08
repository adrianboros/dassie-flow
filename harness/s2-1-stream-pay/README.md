# stream_pay.ts

Pays over STREAM from one dev node to another, through the payer's BTP endpoint, as Dassie's
`tests/e2e/scenarios_test.ts` (`pay`) does. Used in `evidence/s2-1-periphery.md`. It is not part of
Dassie and changes nothing in it.

Run from a scratch directory (outside both repositories) holding: this file; a copy of
`dassie/tests/e2e/btp.ts` and `dassie/tests/e2e/package.json`'s `imports` (`#ws` to `ws`,
`#ilp-plugin-btp` to `ilp-plugin-btp`) in a `package.json` with `"type": "module"`; and a symlink
`node_modules` to `dassie/tests/e2e/node_modules`.

    . ~/.nvm/nvm.sh && nvm use 26 --silent
    node stream_pay.ts <state-dir> d1 d2 2000000000      # nano-dollars; $2.00

It reads the dev server's state directory (IPC sockets, `tls/ca.pem`), so the dev server must be
running with that `--state-dir`.
