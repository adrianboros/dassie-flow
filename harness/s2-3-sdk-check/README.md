# S2.3 SDK check (throwaway)

Drives the Open Payments Elixir SDK (`open_payments_elixir` 1.0.0 from Hex) through one payment
against nodes of a local Dassie dev scenario, and records each operation's result and every HTTP
exchange. Results: [`../../evidence/s2-3-sdk-on-dassie.md`](../../evidence/s2-3-sdk-on-dassie.md).
Not part of the orchestrator; kept so the check can be repeated.

- `lib/run.ex`: the flow, one `RESULT <operation> pass|fail …` line per operation.
- `lib/dev_route.ex`: a Req adapter (the SDK's `adapter` transport option) that sends
  `https://dN.localhost/…` to node N's port (`5000 + N + offset`) and writes a redacted JSON-lines
  record.
- `lib/client_server.ex`: the client's wallet address, key set and finish URI on
  `https://localhost:<port>`, as Dassie's `tests/e2e/third_party_test.ts` serves them.

## Run

A dev scenario running without the 443 proxy (for example `kidgarten-demo` at offset 23000), Elixir
1.17+, `mkcert` with its CA trusted by the system. In a local directory outside the repository:

    S=~/dassie-dev/s2-3-sdk; mkdir -p $S
    openssl genpkey -algorithm ed25519 -out $S/client-ed25519.pem
    (cd $S && mkcert -cert-file client-cert.pem -key-file client-cert-key.pem localhost 127.0.0.1)

Then here:

    mix deps.get
    S23_OFFSET=23000 S23_RECORD=$S/record.jsonl S23_STATE=$S S23_CLIENT_PORT=33401 \
    S23_PAYER=https://d5.localhost/pay/dsusd S23_PAYEE=https://d6.localhost/pay/dsusd \
    S23_AMOUNT=1000000000 mix run -e 'S23.Run.main()'

When it prints `APPROVE …`, open the full URL (in `$S/interact-redirect.txt`) in a browser signed in
to the payer's wallet (the dev dashboard's "Open dN's wallet" link) and approve; the run then
continues. `S23_DEBIT` sets the debit limit in the payer's units (default twice `S23_AMOUNT`);
`S23_CLI` names the snippets CLI escript to run the reads at the end. The key, certificates and
token files stay in `$S`; never commit them.
