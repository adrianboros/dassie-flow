# Front door checks (D7)

Tools that resolve wallet addresses under a dev front door, check each answer's Dassie node
signature, and show what something at the front door's position sees and can change. Results:
[`../../evidence/s5-3-d7.md`](../../evidence/s5-3-d7.md).

| File | What |
|---|---|
| [`verify.ts`](verify.ts) | An independent check of a node's signed Open Payments answer (RFC 9421, tag `dassie`): covered components, `Content-Digest`, node ID from the `keyid`'s two keys, Ed25519 signature, `created`. Node's `crypto` only; reusable. |
| [`probe.ts`](probe.ts) | Sends a plan of requests to the front door's port, keeping each name for TLS and `Host`, and prints one JSON line per request with the verifier's verdict. |
| [`tamper-door.ts`](tamper-door.ts) | A stand-in for a dishonest front door, for experiments on loopback: `MODE=pass|body|strip|resign|replay`. It logs what it sees, secrets redacted. |
| [`resolve.exs`](resolve.exs) | Resolves wallet addresses and key sets with the Open Payments Elixir SDK (`open_payments_elixir` 1.0.1) through the front door's port. |
| [`grant.exs`](grant.exs) | With the SDK as an authenticated client: an incoming-payment grant, an incoming payment, and an interactive outgoing grant left pending. Approves nothing. |
| `plan-run1.json`, `plan-run2.json`, `plan-tamper.json` | The probe plans used in the evidence. |

## Use

A `kidgarten-demo` network running with the three patches (see
`../../notes/running-the-dev-network.md`, "The demo network, from clean"), at some offset; the front
door is on `127.0.0.1:<10300 + offset>`. Node 26 and Elixir 1.17+. `<state>` is the dev server's
state directory. From this folder:

    node probe.ts <state>/tls/ca.pem <port> kidgarten.localhost plan-run1.json
    elixir resolve.exs <state>/tls/ca.pem <port> https://<node ID>.kidgarten.localhost/pay/xrp
    MODE=body node tamper-door.ts <state>/front-door/front-door.pem <state>/front-door/front-door-key.pem \
      <state>/tls/ca.pem <door port> <port>      # then point probe.ts or resolve.exs at <door port>
    elixir grant.exs <state>/tls/ca.pem <port or door port> <state>/tls/localhost.pem \
      <state>/tls/localhost-key.pem <client port> <client-ed25519.pem> https://<node ID>.kidgarten.localhost/pay/xrp

`client-ed25519.pem` is a fresh key (`openssl genpkey -algorithm ed25519`), kept outside the
repository. Nothing here needs port 443.

## Traps

- No resolver knows the dev front door's domain. Erlang and browsers resolve `*.localhost` to
  loopback; Node's `https` is given `127.0.0.1` with the name as `servername`.
- The front door serves its names on the default port only. A `Host` carrying the port gets 421, so
  the SDK adapter sets `Host` to the bare name.
- The SDK builds a bare `Req.Request`, and `put_option/3` refuses options it never registered, so
  the adapter merges `connect_options` into the options map.
