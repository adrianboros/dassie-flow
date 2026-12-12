defmodule Orchestrator.Provider.OpenPayments.Transport do
  @moduledoc """
  A Req adapter for the SDK's `adapter` transport option (*source:* the SDK README, "Public
  wallet discovery": "A Req adapter module can be supplied"). It does three things around the
  ordinary Finch call:

  1. **Routes a front-door name.** A request for `https://<name>.<domain>/…` on port 443, where
     `<domain>` is the front door's (`:front_door_domain`), is sent to the front door's own
     port (`:front_door_port`), keeping the name for TLS and the Host header. In a dev run
     without the port-443 proxy the front door listens on a high port, and a node behind it
     is named without one (*source:* `notes/demo-network.md`, "The front door"). Everything
     else is sent as it is.
  2. **Remembers the provider's clock.** The `Date` header of the last response goes to the
     process dictionary (`last_date/0`), which the adapter uses as `providerTime` of a list
     (adapter contract §5.3).
  3. **Records the traffic.** With `:record_file` set, every request and response is appended
     to it as a JSON line, tokens, signatures, nonces, interaction keys and STREAM secrets
     redacted.

  Settings are the `:orchestrator, Orchestrator.Provider.OpenPayments` application
  environment: `:front_door_domain`, `:front_door_port`, `:record_file`.
  """

  @secret_keys ~w(sharedSecret interact_ref hash nonce finish)
  @kept_headers ~w(content-type host authorization signature signature-input content-digest www-authenticate location date)

  def run(%Req.Request{} = request) do
    original = request.url
    Process.delete(:op_last_date)
    {request, result} = Req.Finch.run(%{request | url: route(original)})

    with %Req.Response{} = r <- result,
         [date | _] <- Req.Response.get_header(r, "date") do
      Process.put(:op_last_date, date)
    end

    record(request, original, result)
    {%{request | url: original}, result}
  end

  @doc "The `Date` header of the last response this process received, or nil."
  def last_date, do: Process.get(:op_last_date)

  @doc "A `Date` header as a DateTime, or nil."
  def parse_http_date(nil), do: nil

  def parse_http_date(text) do
    # IMF-fixdate: "Sun, 06 Nov 1994 08:49:37 GMT"
    with [_, d, mon, y, h, mi, s] <-
           Regex.run(~r/\A\w{3}, (\d\d) (\w{3}) (\d{4}) (\d\d):(\d\d):(\d\d) GMT\z/, text),
         m when m != nil <-
           Enum.find_index(~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec), &(&1 == mon)),
         {:ok, dt} <-
           DateTime.new(
             Date.new!(String.to_integer(y), m + 1, String.to_integer(d)),
             Time.new!(String.to_integer(h), String.to_integer(mi), String.to_integer(s)),
             "Etc/UTC"
           ) do
      dt
    else
      _ -> nil
    end
  end

  defp config(key),
    do:
      :orchestrator
      |> Application.get_env(Orchestrator.Provider.OpenPayments, [])
      |> Keyword.get(key)

  defp route(%URI{scheme: "https", port: 443, host: host} = uri) do
    domain = config(:front_door_domain)
    port = config(:front_door_port)

    if domain && port && String.ends_with?(host, "." <> domain),
      do: %{uri | port: port},
      else: uri
  end

  defp route(uri), do: uri

  defp record(request, url, result) do
    case config(:record_file) do
      nil ->
        :ok

      file ->
        entry = %{
          at: DateTime.utc_now() |> DateTime.to_iso8601(),
          label: Process.get(:op_label),
          method: request.method |> to_string() |> String.upcase(),
          url: URI.to_string(url),
          sent_to_port: route(url).port,
          request_headers: headers(request.headers),
          request_body: body(request.body),
          response:
            case result do
              %Req.Response{} = r ->
                %{status: r.status, headers: headers(r.headers), body: body(r.body)}

              error ->
                %{transport_error: inspect(error)}
            end
        }

        File.write!(file, [Jason.encode!(entry), "\n"], [:append])
    end
  end

  defp headers(headers) do
    for {name, values} <- headers,
        name = String.downcase(name),
        name in @kept_headers,
        into: %{} do
      value = values |> List.wrap() |> Enum.join(", ")

      value =
        case name do
          "authorization" -> String.replace(value, ~r/(GNAP)\s+\S+/, "\\1 <redacted>")
          "signature" -> "<redacted>"
          _ -> value
        end

      {name, value}
    end
  end

  defp body(nil), do: nil
  defp body(""), do: nil

  defp body(data) do
    text = IO.iodata_to_binary(data)

    case Jason.decode(text) do
      {:ok, json} -> redact(json, nil)
      {:error, _} -> %{non_json_bytes: byte_size(text)}
    end
  end

  @doc "Redacts access-token values, secrets and the key in an interaction URL."
  def redact(map, parent) when is_map(map) do
    Map.new(map, fn
      {"value", _v} when parent in ["access_token", "continue_token"] ->
        {"value", "<redacted>"}

      {k, _v} when k in @secret_keys ->
        {k, "<redacted>"}

      {"redirect", url} when is_binary(url) ->
        {"redirect", interact_url(url)}

      {"ilpAddress", a} when is_binary(a) ->
        {"ilpAddress", ilp_address(a)}

      {"access_token", v} ->
        {"access_token", redact(v, "access_token")}

      {k, v} ->
        {k,
         redact(
           v,
           if(parent == "continue" and k == "access_token", do: "continue_token", else: k)
         )}
    end)
  end

  def redact(list, parent) when is_list(list), do: Enum.map(list, &redact(&1, parent))
  def redact(value, _parent), do: value

  def interact_url(url),
    do: String.replace(url, ~r{(/gnap/interact/[^/]+/)[^/?]+}, "\\1<redacted>")

  defp ilp_address(address), do: String.replace(address, ~r/\.[^.]+\z/, ".<redacted>")
end
