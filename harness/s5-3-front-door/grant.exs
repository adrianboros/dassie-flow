# Asks a periphery node behind a dev front door for grants and an incoming payment with the
# Open Payments Elixir SDK (open_payments_elixir 1.0.1), so that whatever sits at the front
# door's position (tamper-door.ts in `pass` mode) logs what it sees. Approves nothing.
#
#   elixir grant.exs <ca.pem> <door port> <client cert.pem> <client key.pem> <client port> \
#     <client-ed25519.pem> <wallet address URL>
#
# 1. a non-interactive incoming-payment grant, 2. an incoming payment with its token,
# 3. an interactive outgoing-payment grant, left pending. Prints one JSON line per step,
# tokens and secrets reduced to whether they were there.

Mix.install([{:open_payments_elixir, "1.0.1"}, {:bandit, "~> 1.6"}, {:plug, "~> 1.16"}])

defmodule S53.Route do
  def run(%Req.Request{} = request) do
    original = request.url

    request =
      if original.port == 443 do
        port = String.to_integer(System.fetch_env!("S53_PORT"))
        ca = System.fetch_env!("S53_CA")

        %{request | url: %{original | port: port}}
        |> Req.Request.put_header("host", original.host)
        |> then(fn r ->
          connect = Keyword.put(r.options[:connect_options] || [], :transport_opts, cacertfile: ca)
          %{r | options: Map.put(r.options, :connect_options, connect)}
        end)
      else
        ca = System.fetch_env!("S53_CA")
        connect = Keyword.put(request.options[:connect_options] || [], :transport_opts, cacertfile: ca)
        %{request | options: Map.put(request.options, :connect_options, connect)}
      end

    {request, result} =
      try do
        Req.Finch.run(request)
      rescue
        e -> {request, e}
      end

    {%{request | url: original}, result}
  end
end

defmodule S53.ClientServer do
  use Plug.Router
  plug :match
  plug :dispatch

  get "/client/jwks.json", do: json(conn, %{"keys" => [:persistent_term.get(:s53_jwk)]})

  get "/client" do
    origin = :persistent_term.get(:s53_origin)

    json(conn, %{
      "id" => origin <> "/client",
      "publicName" => "S5.3 front door check",
      "assetCode" => "XRP",
      "assetScale" => 9,
      "authServer" => origin <> "/auth",
      "resourceServer" => origin
    })
  end

  match _, do: Plug.Conn.send_resp(conn, 404, "Not Found")

  defp json(conn, data) do
    conn |> Plug.Conn.put_resp_content_type("application/json") |> Plug.Conn.send_resp(200, JSON.encode!(data))
  end
end

alias OpenPayments.{Client, Grant, IncomingPayment, Key, WalletAddress}

[ca, door_port, cert, cert_key, client_port, key_file, address] = System.argv()
System.put_env("S53_CA", ca)
System.put_env("S53_PORT", door_port)
origin = "https://localhost:#{client_port}"
{:ok, key} = Key.from_file(key_file, "s53-key")
:persistent_term.put(:s53_jwk, key |> Key.public_jwk() |> OpenPayments.Types.JWK.to_map())
:persistent_term.put(:s53_origin, origin)

{:ok, _} =
  Bandit.start_link(plug: S53.ClientServer, scheme: :https, ip: {127, 0, 0, 1}, port: String.to_integer(client_port),
    certfile: cert, keyfile: cert_key)

transport = [adapter: S53.Route]
{:ok, public} = Client.new_public(transport)

{:ok, client} =
  Client.new_authenticated([wallet_address: origin <> "/client", key: key, allow_wallet_address_port: true] ++ transport)

out = fn step, result ->
  summary =
    case result do
      {:ok, value} -> %{ok: true, value: value}
      {:error, e} -> %{ok: false, error: inspect(e, structs: false) |> String.slice(0, 600)}
    end

  IO.puts(JSON.encode!(%{at: DateTime.utc_now() |> DateTime.to_iso8601(), step: step, result: summary}))
  result
end

{:ok, wa} = WalletAddress.get(public, address)
out.("wallet_address.get", {:ok, %{id: wa.id, auth_server: wa.auth_server}})

{:ok, g} =
  Grant.request(client, wa.auth_server, %{
    "client" => origin <> "/client",
    "access_token" => %{"access" => [%{"type" => "incoming-payment", "actions" => ["create", "read"]}]}
  })
  |> then(&out.("grant.request(incoming)", (case &1 do
    {:ok, g} -> {:ok, %{access_token_present: g.access_token != nil}}
    e -> e
  end)) && &1)

amount = %{"value" => "1000000000", "assetCode" => wa.asset_code, "assetScale" => wa.asset_scale}

{:ok, incoming} =
  IncomingPayment.create(client, wa.resource_server, %{"walletAddress" => wa.id, "incomingAmount" => amount},
    access_token: g.access_token)
  |> then(&out.("incoming_payment.create", (case &1 do
    {:ok, ip} -> {:ok, %{id: ip.id, methods: Enum.map(ip.methods || [], fn m -> m |> Map.from_struct() |> Map.keys() end)}}
    e -> e
  end)) && &1)

result =
  Grant.request(client, wa.auth_server, %{
    "client" => origin <> "/client",
    "access_token" => %{
      "access" => [
        %{"type" => "quote", "actions" => ["create", "read"]},
        %{"type" => "outgoing-payment", "actions" => ["create", "read"], "identifier" => wa.id,
          "limits" => %{"receiver" => incoming.id, "debitAmount" => amount}}
      ]
    },
    "interact" => %{
      "start" => ["redirect"],
      "finish" => %{"method" => "redirect", "uri" => origin <> "/finish", "nonce" => "s53-nonce-not-secret"}
    }
  })

case result do
  {:ok, pending} ->
    File.write!(Path.join(System.get_env("S53_OUT", "."), "interact-redirect.txt"), pending.interact.redirect)

    out.("grant.request(outgoing, interactive)",
      {:ok, %{redirect: String.replace(pending.interact.redirect, ~r{(/gnap/interact/[^/]+/)[^/?]+}, "\\1<redacted>"),
        continue_present: pending.continue != nil, access_token_present: pending.access_token != nil}})

  e ->
    out.("grant.request(outgoing, interactive)", e)
end
