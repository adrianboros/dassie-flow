# Periphery receive probe

Two small tools that show whether a periphery node (d8, d9, d10 of `kidgarten-demo`) can receive
money, used in [`../../evidence/s15dec-periphery-collector.md`](../../evidence/s15dec-periphery-collector.md).
They are not part of Dassie and change nothing in it.

| File | What |
|---|---|
| [`receive.exs`](receive.exs) | With the Open Payments Elixir SDK 1.0.1 as an authenticated client: `create` resolves a wallet address, gets an incoming-payment grant and creates an incoming payment (its id, token and STREAM method go to a state file); `creds` writes the STREAM credentials as JSON; `read` reads the payment back. Approves nothing and pays nothing. Derived from `../s5-3-front-door/grant.exs` (same routing adapter, client server and arguments). |
| [`pay_to.ts`](pay_to.ts) | `../s2-1-stream-pay/stream_pay.ts` changed to pay STREAM credentials it is given (from `receive.exs creds`) instead of creating the incoming payment over IPC, from the payer node's own BTP endpoint. |

## Use

A `kidgarten-demo` network running with the three patches (see `../../notes/running-the-dev-network.md`)
at some offset; the front door is on `127.0.0.1:<10300 + offset>`. Node 26, Elixir 1.17+, a fresh
client key (`openssl genpkey -algorithm ed25519`, kept outside the repository), and a scratch
directory set up as `../s2-1-stream-pay/README.md` says for `pay_to.ts`.

    elixir receive.exs create <state>/tls/ca.pem <door port> <state>/tls/localhost.pem \
      <state>/tls/localhost-key.pem <client port> <client-ed25519.pem> \
      https://<node ID>.kidgarten.localhost/pay/dsusd <state file> 1     # 1 = amount in asset units
    elixir receive.exs creds ...same arguments...
    node pay_to.ts <state> d8 <state file>.json 1000000000 hub-xrpl-testnet-dsusd+usd
    elixir receive.exs read ...same arguments...

Nothing here needs port 443: the client connects to the front door's port. A periphery node paying
over Open Payments (`../s5-1-books/opay.ts`) does need the forwarder, `../dev-443-forwarder/`.
The state file holds a token and the payment's STREAM secret: never commit it.
