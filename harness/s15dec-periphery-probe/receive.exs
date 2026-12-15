# Receives on a periphery node's wallet address through the dev front door, with the Open Payments
# Elixir SDK (open_payments_elixir 1.0.1): resolves the address, gets an incoming-payment grant,
# creates an incoming payment (create) or reads one back (read). Approves nothing, pays nothing.
# Derived from ../s5-3-front-door/grant.exs (same routing adapter and client server).
#
#   elixir receive.exs create|creds|read <ca.pem> <door port> <client cert.pem> <client key.pem> \
#     <client port> <client-ed25519.pem> <wallet address URL> <state file> [<amount in asset units>]
#
# `create` writes the incoming payment's id, access token and STREAM methods to <state file>
# (test-network secrets; keep it outside the repository); `read` reads the payment back with it.
Mix.install([{:open_payments_elixir, "1.0.1"}, {:bandit, "~> 1.6"}, {:plug, "~> 1.16"}])


defmodule P15.Route do
  def run(%Req.Request{} = request) do
    original = request.url

    request =
      if original.port == 443 do
        port = String.to_integer(System.fetch_env!("P15_PORT"))
        ca = System.fetch_env!("P15_CA")

        %{request | url: %{original | port: port}}
        |> Req.Request.put_header("host", original.host)
        |> then(fn r ->
          connect = Keyword.put(r.options[:connect_options] || [], :transport_opts, cacertfile: ca)
          %{r | options: Map.put(r.options, :connect_options, connect)}
        end)
      else
        ca = System.fetch_env!("P15_CA")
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

defmodule P15.ClientServer do
  use Plug.Router
  plug :match
  plug :dispatch

  get "/client/jwks.json", do: json(conn, %{"keys" => [:persistent_term.get(:p15_jwk)]})

  get "/client" do
    origin = :persistent_term.get(:p15_origin)

    json(conn, %{
      "id" => origin <> "/client",
      "publicName" => "Dec 15 periphery receive probe",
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

[mode, ca, door_port, cert, cert_key, client_port, key_file, address, state_file | rest] = System.argv()
System.put_env("P15_CA", ca)
System.put_env("P15_PORT", door_port)
origin = "https://localhost:#{client_port}"
{:ok, key} = Key.from_file(key_file, "p15-key")
:persistent_term.put(:p15_jwk, key |> Key.public_jwk() |> OpenPayments.Types.JWK.to_map())
:persistent_term.put(:p15_origin, origin)

{:ok, _} =
  Bandit.start_link(plug: P15.ClientServer, scheme: :https, ip: {127, 0, 0, 1}, port: String.to_integer(client_port),
    certfile: cert, keyfile: cert_key)

transport = [adapter: P15.Route]
{:ok, public} = Client.new_public(transport)

{:ok, client} =
  Client.new_authenticated([wallet_address: origin <> "/client", key: key, allow_wallet_address_port: true] ++ transport)

out = fn step, result ->
  summary =
    case result do
      {:ok, value} -> %{ok: true, value: value}
      {:error, e} -> %{ok: false, error: inspect(e, structs: false, limit: 50, printable_limit: 600) |> String.slice(0, 900)}
    end

  IO.puts(JSON.encode!(%{at: DateTime.utc_now() |> DateTime.to_iso8601(), step: step, result: summary}))
  result
end

wa =
  case WalletAddress.get(public, address) do
    {:ok, wa} -> out.("wallet_address.get", {:ok, %{id: wa.id, auth_server: wa.auth_server, resource_server: wa.resource_server, asset_code: wa.asset_code, asset_scale: wa.asset_scale}}); wa
    e -> out.("wallet_address.get", e); System.halt(2)
  end

access = %{"access_token" => %{"access" => [%{"type" => "incoming-payment", "actions" => ["create", "read"]}]}, "client" => origin <> "/client"}

case mode do
  "create" ->
    g =
      case Grant.request(client, wa.auth_server, access) do
        {:ok, g} -> out.("grant.request(incoming)", {:ok, %{access_token_present: g.access_token != nil}}); g
        e -> out.("grant.request(incoming)", e); System.halt(3)
      end

    value = List.first(rest) || "1"
    value = String.to_integer(value) * Integer.pow(10, wa.asset_scale)
    amount = %{"value" => Integer.to_string(value), "assetCode" => wa.asset_code, "assetScale" => wa.asset_scale}

    case IncomingPayment.create(client, wa.resource_server, %{"walletAddress" => wa.id, "incomingAmount" => amount}, access_token: g.access_token) do
      {:ok, ip} ->
        out.("incoming_payment.create", {:ok, %{id: ip.id, incoming_amount: inspect(ip.incoming_amount), received_amount: inspect(ip.received_amount), completed: ip.completed, expires_at: inspect(ip.expires_at), methods: Enum.map(ip.methods || [], fn m -> m |> Map.from_struct() |> Map.keys() end)}})
        File.write!(state_file, :erlang.term_to_binary(%{ip: ip, token: g.access_token, wa: wa}))

      e ->
        out.("incoming_payment.create", e)
        System.halt(4)
    end

  "creds" ->
    # Writes the STREAM credentials of the payment `create` made, as JSON, for pay_to.ts.
    %{ip: ip} = File.read!(state_file) |> :erlang.binary_to_term()
    m = List.first(ip.methods)
    File.write!(state_file <> ".json", JSON.encode!(%{destination: m.ilp_address, secret: m.shared_secret}))
    IO.puts("credentials written to " <> state_file <> ".json")

  "read" ->
    %{ip: ip, token: token} = File.read!(state_file) |> :erlang.binary_to_term()

    case IncomingPayment.get(client, ip.id, access_token: token) do
      {:ok, p} ->
        out.("incoming_payment.get", {:ok, %{id: p.id, incoming_amount: inspect(p.incoming_amount), received_amount: inspect(p.received_amount), completed: p.completed}})

      e ->
        out.("incoming_payment.get", e)
        System.halt(5)
    end
end
