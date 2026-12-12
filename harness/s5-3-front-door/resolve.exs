# Resolves wallet addresses with the Open Payments Elixir SDK (open_payments_elixir 1.0.1,
# the version the orchestrator uses), through a dev front door. One JSON line per address.
#
#   elixir resolve.exs <ca.pem> <front door port> <wallet address URL>...
#
# No resolver knows the dev front door's domain; `*.localhost` resolves to loopback here, so
# the adapter below only sends `https://<name>/…` on port 443 to the front door's port and
# trusts the dev CA. TLS server name and Host stay the wallet address's name. The SDK checks
# no Dassie signature: what it prints is what the front door handed it.

Mix.install([{:open_payments_elixir, "1.0.1"}])

defmodule S53.Route do
  def run(%Req.Request{} = request) do
    port = String.to_integer(System.fetch_env!("S53_PORT"))
    ca = System.fetch_env!("S53_CA")
    original = request.url
    url = if original.port == 443, do: %{original | port: port}, else: original

    # A front door serves its names on the default port only: Host must be the bare name,
    # or it answers 421 (runtime observation, evidence/s5-3-d7.md).
    request =
      %{request | url: url}
      |> Req.Request.put_header("host", original.host)
      |> then(fn r ->
        # The SDK builds a bare Req.Request, so put_option/3 would refuse an option it never
        # registered; merge into the map instead.
        connect = Keyword.put(r.options[:connect_options] || [], :transport_opts, cacertfile: ca)
        %{r | options: Map.put(r.options, :connect_options, connect)}
      end)

    {request, result} =
      try do
        Req.Finch.run(request)
      rescue
        e -> {request, e}
      end

    if System.get_env("S53_DEBUG"), do: IO.inspect(result, label: "adapter", limit: 8)
    {%{request | url: original}, result}
  end
end

[ca, port | addresses] = System.argv()
System.put_env("S53_CA", ca)
System.put_env("S53_PORT", port)
{:ok, client} = OpenPayments.Client.new_public(adapter: S53.Route)

for address <- addresses do
  result =
    case OpenPayments.WalletAddress.get(client, address) do
      {:ok, wa} -> %{ok: true, wallet_address: Map.from_struct(wa)}
      {:error, e} -> %{ok: false, error: inspect(e, structs: false)}
    end

  keys =
    case OpenPayments.WalletAddress.get_keys(client, address) do
      {:ok, jwks} -> %{ok: true, kids: Enum.map(jwks.keys, & &1.kid)}
      {:error, e} -> %{ok: false, error: inspect(e, structs: false)}
    end

  IO.puts(
    JSON.encode!(%{
      at: DateTime.utc_now() |> DateTime.to_iso8601(),
      client: "open_payments_elixir 1.0.1",
      address: address,
      via_port: String.to_integer(port),
      get: result,
      get_keys: keys
    })
  )
end
