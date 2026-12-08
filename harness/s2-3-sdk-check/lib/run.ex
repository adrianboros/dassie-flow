defmodule S23.Run do
  @moduledoc """
  The Open Payments payment flow, operation by operation, from the SDK to a
  Dassie dev node: discovery, a receiving grant and incoming payment on the
  payee, an interactive outgoing grant on the payer (approved by the node's
  owner in the node's wallet), a quote, an outgoing payment, and status reads.

  Each operation's outcome is printed as one line `RESULT <label> pass|fail ...`;
  the HTTP exchanges are in the `S23_RECORD` file (see `S23.DevRoute`).

  Settings (environment): `S23_OFFSET`, `S23_RECORD`, `S23_STATE` (a local
  directory for the key, certificates and tokens; never committed),
  `S23_CLIENT_PORT`, `S23_PAYER` and `S23_PAYEE` (wallet addresses without a
  port, e.g. `https://d5.localhost/pay/dsusd`), `S23_AMOUNT` (receive amount in
  the payee's units), `S23_CLI` (optional: the snippets CLI escript, run for the
  reads at the end).
  """
  alias OpenPayments.{Client, Grant, IncomingPayment, Interaction, Key, OutgoingPayment, Quote, WalletAddress}

  @key_id "s23-key"

  defmacrop check(label, expr) do
    quote do: do_check(unquote(label), fn -> unquote(expr) end)
  end


  def main do
    state = System.fetch_env!("S23_STATE")
    port = String.to_integer(System.get_env("S23_CLIENT_PORT", "33401"))
    origin = "https://localhost:#{port}"
    client_wallet = origin <> "/client"
    key_file = Path.join(state, "client-ed25519.pem")

    {:ok, key} = Key.from_file(key_file, @key_id)
    jwk = key |> Key.public_jwk() |> OpenPayments.Types.JWK.to_map()
    :persistent_term.put(:s23_jwk, jwk)
    :persistent_term.put(:s23_origin, origin)
    :persistent_term.put(:s23_waiter, self())

    {:ok, _} =
      Bandit.start_link(
        plug: S23.ClientServer,
        scheme: :https,
        ip: {127, 0, 0, 1},
        port: port,
        certfile: Path.join(state, "client-cert.pem"),
        keyfile: Path.join(state, "client-cert-key.pem")
      )

    transport = [adapter: S23.DevRoute, receive_timeout: 30_000, request_timeout: 30_000]
    {:ok, public} = Client.new_public(transport)

    # The SDK's own client identity must be a port-less HTTPS wallet URL; the
    # one the node can reach has a port, so grants name it explicitly.
    {:ok, client} =
      Client.new_authenticated(
        [wallet_address: "https://localhost/client", key: key] ++ transport
      )

    payer_url = System.fetch_env!("S23_PAYER")
    payee_url = System.fetch_env!("S23_PAYEE")
    amount = System.get_env("S23_AMOUNT", "1000000000")

    # 1. Discovery with the port the node actually has.
    with_port = String.replace(payee_url, ".localhost/", ".localhost:#{port_of(payee_url)}/")
    check("wallet_address.get(with port)", WalletAddress.get(public, with_port))

    # 2. Discovery without a port (sent to the node's port by S23.DevRoute).
    {:ok, payee} = check("wallet_address.get(payee)", WalletAddress.get(public, payee_url))
    {:ok, payer} = check("wallet_address.get(payer)", WalletAddress.get(public, payer_url))
    check("wallet_address.get_keys(payee)", WalletAddress.get_keys(public, payee_url))

    # 3. A receiving grant with the SDK's default client field (port-less).
    check(
      "grant.request(incoming, default client)",
      Grant.request(client, payee.auth_server, incoming_grant(payee, nil))
    )

    # 4. A receiving grant naming the reachable client wallet address.
    {:ok, receiver_grant} =
      check(
        "grant.request(incoming)",
        Grant.request(client, payee.auth_server, incoming_grant(payee, client_wallet))
      )

    receiver_token = receiver_grant.access_token
    receive_amount = %{"value" => amount, "assetCode" => payee.asset_code, "assetScale" => payee.asset_scale}

    {:ok, incoming} =
      check(
        "incoming_payment.create",
        IncomingPayment.create(
          client,
          payee.resource_server,
          %{"walletAddress" => payee.id, "incomingAmount" => receive_amount},
          access_token: receiver_token
        )
      )

    check("incoming_payment.get", IncomingPayment.get(client, incoming.id, access_token: receiver_token))
    check("incoming_payment.get_public", IncomingPayment.get_public(public, incoming.id))

    # 5. The payer's interactive grant.
    client_nonce = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)

    # The debit limit, in the payer's asset: S23_DEBIT, or twice the receive amount.
    debit_amount = %{"value" => System.get_env("S23_DEBIT", Integer.to_string(String.to_integer(amount) * 2)), "assetCode" => payer.asset_code, "assetScale" => payer.asset_scale}

    outgoing_grant = fn limits ->
      Grant.request(client, payer.auth_server, %{
        "client" => client_wallet,
        "access_token" => %{
          "access" => [
            %{"type" => "quote", "actions" => ["create", "read"]},
            %{"type" => "outgoing-payment", "actions" => ["create", "read"], "identifier" => payer.id, "limits" => limits}
          ]
        },
        "interact" => %{
          "start" => ["redirect"],
          "finish" => %{"method" => "redirect", "uri" => origin <> "/finish", "nonce" => client_nonce}
        }
      })
    end

    # As the SDK README's staged example writes it: a receive limit alone.
    check("grant.request(outgoing, receive limit only)",
      outgoing_grant.(%{"receiver" => incoming.id, "receiveAmount" => receive_amount}))

    both = check("grant.request(outgoing, debit and receive limits)",
      outgoing_grant.(%{"receiver" => incoming.id, "receiveAmount" => receive_amount, "debitAmount" => debit_amount}))

    {:ok, sender_grant} =
      case both do
        {:ok, _} -> both
        _ -> check("grant.request(outgoing, debit limit only)",
               outgoing_grant.(%{"receiver" => incoming.id, "debitAmount" => debit_amount}))
      end

    redirect = sender_grant.interact.redirect
    File.write!(Path.join(state, "interact-redirect.txt"), redirect)
    IO.puts("APPROVE in the payer's wallet (redacted): #{S23.DevRoute.interact_url(redirect)}")

    params =
      receive do
        {:finish, params} -> params
      after
        540_000 -> raise "no approval within 9 minutes"
      end

    hash_context = [
      client_nonce: client_nonce,
      server_nonce: sender_grant.interact.finish,
      interact_ref: params["interact_ref"],
      grant_endpoint: payer.auth_server
    ]

    # The SDK's default encoding (padded Base64), then GNAP's base64url.
    check("interaction.verify_hash(default encoding)", Interaction.verify_hash(params["hash"], hash_context))
    check("interaction.verify_hash(base64url)", Interaction.verify_hash(params["hash"], [encoding: :base64url] ++ hash_context))

    {:ok, sender_grant} =
      check(
        "grant.continue",
        Grant.continue(client, sender_grant.continue, %{"interact_ref" => params["interact_ref"]})
      )

    sender_token = sender_grant.access_token

    {:ok, quote} =
      check(
        "quote.create",
        Quote.create(
          client,
          payer.resource_server,
          %{"walletAddress" => payer.id, "receiver" => incoming.id, "method" => "ilp"},
          access_token: sender_token
        )
      )

    check("quote.get", Quote.get(client, quote.id, access_token: sender_token))

    {:ok, outgoing} =
      check(
        "outgoing_payment.create",
        OutgoingPayment.create(
          client,
          payer.resource_server,
          %{"walletAddress" => payer.id, "quoteId" => quote.id},
          access_token: sender_token
        )
      )

    wait_until(fn ->
      match?({:ok, %{completed: true}}, IncomingPayment.get(client, incoming.id, access_token: receiver_token)) or
        match?({:ok, %{failed: true}}, OutgoingPayment.get(client, outgoing.id, access_token: sender_token))
    end, 60)

    final = OutgoingPayment.get(client, outgoing.id, access_token: sender_token)
    check("outgoing_payment.get(final)", final)

    check(
      "outgoing_payment.list",
      OutgoingPayment.list(client, payer.resource_server, payer.id, access_token: sender_token)
    )

    check(
      "outgoing_payment.get_grant_spent_amounts",
      OutgoingPayment.get_grant_spent_amounts(client, payer.resource_server, access_token: sender_token)
    )

    check("incoming_payment.get(after)", IncomingPayment.get(client, incoming.id, access_token: receiver_token))

    check(
      "incoming_payment.list",
      IncomingPayment.list(client, payee.resource_server, payee.id, access_token: receiver_token)
    )

    check("incoming_payment.complete", IncomingPayment.complete(client, incoming.id, access_token: receiver_token))

    run_cli(state, key_file, incoming.id, receiver_token, quote.id, outgoing.id, sender_token)
    IO.puts("DONE")
  end

  defp incoming_grant(payee, client_wallet) do
    grant = %{
      "access_token" => %{
        "access" => [
          %{"type" => "incoming-payment", "actions" => ["create", "read", "list", "complete"], "identifier" => payee.id}
        ]
      }
    }

    if client_wallet, do: Map.put(grant, "client", client_wallet), else: grant
  end

  defp port_of(url) do
    [_, n] = Regex.run(~r{//d(\d+)\.localhost/}, url)
    5000 + String.to_integer(n) + String.to_integer(System.get_env("S23_OFFSET", "0"))
  end

  # Unrecorded polling reads are labelled so they can be told apart in the record.
  defp wait_until(fun, tries) do
    Process.put(:s23_label, "poll")
    cond do
      fun.() -> :ok
      tries <= 0 -> :timeout
      true -> Process.sleep(2_000); wait_until(fun, tries - 1)
    end
  end

  # Runs the snippets CLI for reads, with the tokens this run obtained (files in S23_STATE).
  defp run_cli(state, key_file, incoming_id, receiver_token, quote_id, outgoing_id, sender_token) do
    case System.get_env("S23_CLI") do
      nil ->
        :ok

      cli ->
        env_file = Path.join(state, "cli.env")
        File.write!(env_file, "WALLET_ADDRESS=https://localhost/client\nKEY_ID=#{@key_id}\nPRIVATE_KEY_FILE=#{key_file}\n")
        rt = Path.join(state, "receiver-token.txt")
        st = Path.join(state, "sender-token.txt")
        File.write!(rt, receiver_token.value)
        File.write!(st, sender_token.value)

        for {label, args} <- [
              {"cli incoming get-public", ["incoming", "get-public", incoming_id, "--json"]},
              {"cli incoming get", ["incoming", "get", incoming_id, "--access-token-file", rt, "--json", "--env-file", env_file]},
              {"cli quote get", ["quote", "get", quote_id, "--access-token-file", st, "--json", "--env-file", env_file]},
              {"cli outgoing get", ["outgoing", "get", outgoing_id, "--access-token-file", st, "--json", "--env-file", env_file]},
              {"cli wallet get(with port)", ["wallet", "get", String.replace(incoming_id, ~r{/incoming-payments/.*}, "/pay/dsusd")]}
            ] do
          {out, status} = System.cmd(cli, args, stderr_to_stdout: true)
          out = String.replace(out, [receiver_token.value, sender_token.value], "<redacted>")
          IO.puts("RESULT #{label} #{if status == 0, do: "pass", else: "fail"} exit=#{status} #{String.trim(out)}")
        end
    end
  end

  defp do_check(label, fun) do
    Process.put(:s23_label, label)
    result = fun.()

    line =
      case result do
        :ok -> "pass"
        {:ok, value} -> "pass " <> summary(value)
        {:error, %OpenPayments.Error{} = e} ->
          "fail kind=#{e.kind} status=#{inspect(e.status)} code=#{inspect(e.code)} description=#{inspect(e.description)} validation=#{inspect(e.validation_errors)}"
        other -> "fail #{inspect(other)}"
      end

    IO.puts("RESULT #{label} #{line}")
    result
  end

  defp summary(value) do
    value
    |> Jason.encode!()
    |> Jason.decode!()
    |> S23.DevRoute.redact(nil)
    |> Jason.encode!()
  rescue
    _ -> inspect(value, limit: 20)
  end
end
