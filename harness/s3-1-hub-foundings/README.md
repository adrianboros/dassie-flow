# foundings.ts

Lists each named dev node's hub foundings over its owner socket (`listHubFoundings`), to see which
node sponsored a scenario's hubs. Used in `evidence/s3-1-demo-scenario.md`. It is not part of Dassie
and changes nothing in it. Stage 5 is `FOUNDED` (Dassie's RPC enum `HubFoundingStage`).

Set it up beside `../s2-1-stream-pay/stream_pay.ts` (same scratch directory and `node_modules`), then:

    . ~/.nvm/nvm.sh && nvm use 26 --silent
    node foundings.ts <state-dir> d1 d2 d5

It reads the dev server's state directory path to find the sockets, so pass it exactly as the dev
server was given it (absolute).
