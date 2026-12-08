defmodule S23.DevRoute do
  @moduledoc """
  A Req adapter (the SDK's `adapter` transport option) for a local Dassie dev
  scenario run without its proxy on port 443.

  1. A request for `https://dN.localhost/...` (no port, so port 443) is sent to
     node N's own HTTPS port, `5000 + N + offset`, keeping the name for TLS and
     the Host header. Requests that carry a port are sent as they are.
  2. Every request and response is appended to a JSON-lines file, with tokens,
     signatures, nonces, interaction references and STREAM secrets redacted.

  Settings: `S23_OFFSET` (the scenario's port offset), `S23_RECORD` (the file).
  """

  @secret_keys ~w(sharedSecret interact_ref hash nonce finish)

  def run(%Req.Request{} = request) do
    original = request.url
    {request, result} = Req.Finch.run(%{request | url: route(original)})
    record(request, original, result)
    {%{request | url: original}, result}
  end

  defp route(%URI{scheme: "https", host: host, port: 443} = uri) do
    case Regex.run(~r/\Ad(\d+)\.localhost\z/, host) do
      [_, n] -> %{uri | port: 5000 + String.to_integer(n) + offset()}
      nil -> uri
    end
  end

  defp route(uri), do: uri

  defp offset, do: String.to_integer(System.get_env("S23_OFFSET", "0"))

  defp record(request, url, result) do
    entry = %{
      at: DateTime.utc_now() |> DateTime.to_iso8601(),
      label: Process.get(:s23_label),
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

    File.write!(System.fetch_env!("S23_RECORD"), [Jason.encode!(entry), "\n"], [:append])
  end

  @kept_headers ~w(content-type host authorization signature signature-input content-digest www-authenticate location)

  defp headers(headers) do
    for {name, values} <- headers, name = String.downcase(name), name in @kept_headers, into: %{} do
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

  # Access-token values, secrets and the key in an interaction URL.
  def redact(map, parent) when is_map(map) do
    Map.new(map, fn
      {"value", _v} when parent in ["access_token", "continue_token"] -> {"value", "<redacted>"}
      {k, _v} when k in @secret_keys -> {k, "<redacted>"}
      {"redirect", url} when is_binary(url) -> {"redirect", interact_url(url)}
      {"ilpAddress", a} when is_binary(a) -> {"ilpAddress", ilp_address(a)}
      {"access_token", v} when is_map(v) -> {"access_token", redact(v, "access_token")}
      {"access_token", v} -> {"access_token", redact(v, "access_token")}
      {k, v} -> {k, redact(v, if(parent == "continue" and k == "access_token", do: "continue_token", else: k))}
    end)
  end

  def redact(list, parent) when is_list(list), do: Enum.map(list, &redact(&1, parent))
  def redact(value, _parent), do: value

  def interact_url(url), do: String.replace(url, ~r{(/gnap/interact/[^/]+/)[^/?]+}, "\\1<redacted>")

  # The token after the receiver's ledger names the connection; keep the rest.
  defp ilp_address(address), do: String.replace(address, ~r/\.[^.]+\z/, ".<redacted>")
end
