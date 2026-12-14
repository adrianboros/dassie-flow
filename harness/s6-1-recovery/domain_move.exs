# D8, part 2: what a parent's node keeps across a change of its front door's domain.
# With the Open Payments Elixir SDK (open_payments_elixir 1.0.1) as an authenticated client:
#
#   elixir domain_move.exs <ca.pem> <door port> <client cert.pem> <client key.pem> <client port> \
#     <client-ed25519.pem> <payer's wallet address, old domain> <new domain> <XRP receiver wallet> <dir>
#
# Before: on the payer's node, an incoming-payment grant and an incoming payment P1 (1 XRP);
# three interactive outgoing grants: A left pending, B approved and continued (its token kept,
# unused), C approved by the owner only after the move. On the receiver, an incoming payment R1.
# The owner approves B by hand (owner RPC decideGrant) and writes the finish URL to <dir>/b.url;
# the script then continues B. After <dir>/moved exists, it repeats each read and use under the
# old and the new name. One JSON line per step; tokens, keys and STREAM secrets are left out.

Mix.install([{:open_payments_elixir, "1.0.1"}, {:bandit, "~> 1.6"}, {:plug, "~> 1.16"}])

defmodule S61.Route do
  def run(%Req.Request{} = request) do
    original = request.url
    ca = System.fetch_env!("S61_CA")

    request =
      if original.port == 443 do
        %{request | url: %{original | port: String.to_integer(System.fetch_env!("S61_PORT"))}}
        |> Req.Request.put_header("host", original.host)
      else
        request
      end

    connect = Keyword.put(request.options[:connect_options] || [], :transport_opts, cacertfile: ca)
    request = %{request | options: Map.put(request.options, :connect_options, connect)}

    {request, result} =
      try do
        Req.Finch.run(request)
      rescue
        e -> {request, e}
      end

    {%{request | url: original}, result}
  end
end

defmodule S61.ClientServer do
  use Plug.Router
  plug :match
  plug :dispatch

  get "/client/jwks.json", do: json(conn, %{"keys" => [:persistent_term.get(:s61_jwk)]})

  get "/client" do
    origin = :persistent_term.get(:s61_origin)

    json(conn, %{"id" => origin <> "/client", "publicName" => "S6.1 domain move check",
      "assetCode" => "XRP", "assetScale" => 9, "authServer" => origin <> "/auth", "resourceServer" => origin})
  end

  match _, do: Plug.Conn.send_resp(conn, 404, "Not Found")

  defp json(conn, data),
    do: conn |> Plug.Conn.put_resp_content_type("application/json") |> Plug.Conn.send_resp(200, JSON.encode!(data))
end

alias OpenPayments.{Client, Grant, IncomingPayment, OutgoingPayment, Quote, WalletAddress}

[ca, door_port, cert, cert_key, client_port, key_file, old_address, new_domain, receiver_wallet, dir] =
  System.argv()

System.put_env("S61_CA", ca)
System.put_env("S61_PORT", door_port)
origin = "https://localhost:#{client_port}"
{:ok, key} = OpenPayments.Key.from_file(key_file, "s61-key")
:persistent_term.put(:s61_jwk, key |> OpenPayments.Key.public_jwk() |> OpenPayments.Types.JWK.to_map())
:persistent_term.put(:s61_origin, origin)

{:ok, _} =
  Bandit.start_link(plug: S61.ClientServer, scheme: :https, ip: {127, 0, 0, 1},
    port: String.to_integer(client_port), certfile: cert, keyfile: cert_key)

transport = [adapter: S61.Route, allow_wallet_address_port: true]
{:ok, public} = Client.new_public(transport)
{:ok, client} = Client.new_authenticated([wallet_address: origin <> "/client", key: key] ++ transport)

old_host = URI.parse(old_address).host
[label | _] = String.split(old_host, ".")
new_host = "#{label}.#{new_domain}"
moved = fn url -> String.replace(url, old_host, new_host) end

summ = fn
  %{__struct__: _} = s -> s |> Map.from_struct() |> Map.drop([:access_token, :methods, :extensions]) |> inspect(limit: 25, printable_limit: 200)
  other -> inspect(other, limit: 25, printable_limit: 200)
end

out = fn step, result ->
  r =
    case result do
      {:ok, v} -> %{ok: true, value: summ.(v)}
      :ok -> %{ok: true}
      {:error, e} -> %{ok: false, error: inspect(e, structs: false, limit: 12, printable_limit: 300) |> String.slice(0, 700)}
    end

  IO.puts(JSON.encode!(%{at: DateTime.utc_now() |> DateTime.to_iso8601(), step: step, result: r}))
  result
end

wait_for = fn file ->
  path = Path.join(dir, file)
  Stream.repeatedly(fn -> Process.sleep(1000); File.exists?(path) end) |> Enum.find(& &1)
  File.read!(path) |> String.trim()
end

xrp = fn v -> %{"value" => v, "assetCode" => "XRP", "assetScale" => 9} end

outgoing_grant = fn wa, tag ->
  Grant.request(client, wa.auth_server, %{
    "client" => origin <> "/client",
    "access_token" => %{"access" => [
      %{"type" => "quote", "actions" => ["create", "read"]},
      %{"type" => "outgoing-payment", "actions" => ["create", "read"], "identifier" => wa.id,
        "limits" => %{"debitAmount" => xrp.("3000000000")}}]},
    "interact" => %{"start" => ["redirect"],
      "finish" => %{"method" => "redirect", "uri" => origin <> "/finish/" <> tag, "nonce" => "s61-nonce-" <> tag}}
  })
end

interact_ref = fn finish_url -> URI.parse(finish_url).query |> URI.decode_query() |> Map.fetch!("interact_ref") end

# --- before the move ---------------------------------------------------------------------------
{:ok, wa} = out.("before: wallet_address.get(old)", WalletAddress.get(public, old_address))

{:ok, gin} =
  out.("before: grant.request(incoming)", Grant.request(client, wa.auth_server, %{
    "client" => origin <> "/client",
    "access_token" => %{"access" => [%{"type" => "incoming-payment", "actions" => ["create", "read", "list", "complete"]}]}}))

{:ok, p1} =
  out.("before: incoming_payment.create(P1, 1 XRP)",
    IncomingPayment.create(client, wa.resource_server, %{"walletAddress" => wa.id, "incomingAmount" => xrp.("1000000000")},
      access_token: gin.access_token))

File.write!(Path.join(dir, "p1.url"), p1.id)

{:ok, rwa} = out.("before: wallet_address.get(receiver)", WalletAddress.get(public, receiver_wallet))

{:ok, rgin} =
  Grant.request(client, rwa.auth_server, %{"client" => origin <> "/client",
    "access_token" => %{"access" => [%{"type" => "incoming-payment", "actions" => ["create", "read"]}]}})

{:ok, r1} =
  out.("before: incoming_payment.create(R1 on the receiver, no amount)",
    IncomingPayment.create(client, rwa.resource_server, %{"walletAddress" => rwa.id},
      access_token: rgin.access_token))

grants =
  for tag <- ~w(a b c), into: %{} do
    {:ok, g} = out.("before: grant.request(outgoing #{tag})", outgoing_grant.(wa, tag))
    File.write!(Path.join(dir, "#{tag}.redirect"), g.interact.redirect)
    {tag, g}
  end

IO.puts(JSON.encode!(%{step: "waiting for #{dir}/b.url (approve B)"}))
{:ok, gb} =
  out.("before: grant.continue(B, approved)",
    Grant.continue(client, grants["b"].continue, %{"interact_ref" => interact_ref.(wait_for.("b.url"))}))

{:ok, _} = out.("before: incoming_payment.get(P1, old)", IncomingPayment.get(client, p1.id, access_token: gin.access_token))

# --- after the move ----------------------------------------------------------------------------
IO.puts(JSON.encode!(%{step: "waiting for #{dir}/moved"}))
wait_for.("moved")

out.("after: wallet_address.get(old)", WalletAddress.get(public, old_address))
{:ok, nwa} = out.("after: wallet_address.get(new)", WalletAddress.get(public, moved.(old_address))) |> then(fn
  {:ok, _} = ok -> ok
  e -> {:ok, e}
end)

out.("after: incoming_payment.get(P1, old URL)", IncomingPayment.get(client, p1.id, access_token: gin.access_token))
out.("after: incoming_payment.get(P1, new URL)", IncomingPayment.get(client, moved.(p1.id), access_token: gin.access_token))
out.("after: incoming_payment.get_public(P1, new URL)", IncomingPayment.get_public(public, moved.(p1.id)))

out.("after: incoming_payment.list(new server, new wallet address)",
  IncomingPayment.list(client, moved.(wa.resource_server), moved.(wa.id), access_token: gin.access_token))
out.("after: incoming_payment.list(new server, old wallet address)",
  IncomingPayment.list(client, moved.(wa.resource_server), wa.id, access_token: gin.access_token))

out.("after: incoming_payment.create(new server, old token)",
  IncomingPayment.create(client, moved.(wa.resource_server), %{"walletAddress" => moved.(wa.id), "incomingAmount" => xrp.("1000000")},
    access_token: gin.access_token))

ca_cont = grants["a"].continue
out.("after: grant.continue(A, pending, old URI)", Grant.continue(client, ca_cont))
out.("after: grant.continue(A, pending, new URI)", Grant.continue(client, %{ca_cont | uri: moved.(ca_cont.uri)}))

IO.puts(JSON.encode!(%{step: "waiting for #{dir}/c.url (approve C after the move)"}))
c_ref = interact_ref.(wait_for.("c.url"))
cc = grants["c"].continue
out.("after: grant.continue(C, approved after the move, old URI)", Grant.continue(client, cc, %{"interact_ref" => c_ref}))
out.("after: grant.continue(C, approved after the move, new URI)",
  Grant.continue(client, %{cc | uri: moved.(cc.uri)}, %{"interact_ref" => c_ref}))

# B's token, issued before the move, used after it
for {which, server, wallet} <- [{"old server, old wallet", wa.resource_server, wa.id},
                                 {"new server, new wallet", moved.(wa.resource_server), moved.(wa.id)},
                                 {"new server, old wallet", moved.(wa.resource_server), wa.id}] do
  case out.("after: quote.create(B's token, #{which})",
         Quote.create(client, server, %{"walletAddress" => wallet, "receiver" => r1.id, "method" => "ilp", "debitAmount" => xrp.("200000000")},
           access_token: gb.access_token)) do
    {:ok, q} ->
      {:ok, op} =
        out.("after: outgoing_payment.create(B's token, #{which})",
          OutgoingPayment.create(client, server, %{"walletAddress" => wallet, "quoteId" => q.id}, access_token: gb.access_token))
        |> then(fn {:ok, _} = ok -> ok; e -> {:ok, e} end)

      Process.sleep(15_000)
      if is_struct(op), do: out.("after: outgoing_payment.get(15 s later)", OutgoingPayment.get(client, op.id, access_token: gb.access_token))
      out.("after: incoming_payment.get(R1)", IncomingPayment.get(client, r1.id, access_token: rgin.access_token))

    _ ->
      :ok
  end
end

_ = nwa
IO.puts(JSON.encode!(%{step: "done"}))
