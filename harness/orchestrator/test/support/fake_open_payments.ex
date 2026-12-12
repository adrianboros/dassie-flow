defmodule Orchestrator.Test.FakeOpenPayments do
  @moduledoc """
  A fake Open Payments server for the adapter tests: a Req `adapter` module (the SDK's
  transport option) that answers from memory instead of the network.

  The response shapes are those *observed* from the dev network's nodes and recorded in the
  S4.2 run (`evidence/s4-2-runs.md`, `evidence/s4-2-recorded-traffic.jsonl`): the wallet
  document, the grant answers, an incoming payment with `methods` while it can still be paid and
  as an empty list once it cannot, a quote, an outgoing payment, the list page and the `Date` header. It
  does not check HTTP signatures. It is a stand-in for those answers, not a model of Dassie.

  Two wallet addresses: the receiver's `https://receiver.example/pay/usd` and the payer's
  `https://payer.example/pay/usd`, both USD scale 9. State is one Agent; tests are not async.
  """
  use Agent

  @receiver "https://receiver.example/pay/usd"
  @payer "https://payer.example/pay/usd"
  def receiver, do: @receiver
  def payer, do: @payer

  def start_link(_ \\ []) do
    Agent.start_link(
      fn ->
        %{
          now: ~U[2026-12-17 10:00:00Z],
          incoming: %{},
          outgoing: %{},
          quotes: %{},
          grants: %{},
          n: 0,
          log: [],
          # script: :ok | {:fail, status, code} for the next call to that label
          script: %{},
          continue: :approve
        }
      end,
      name: __MODULE__
    )
  end

  def state, do: Agent.get(__MODULE__, & &1)
  def log, do: state().log |> Enum.reverse()
  def set_now(t), do: Agent.update(__MODULE__, &%{&1 | now: t})
  def script(label, what), do: Agent.update(__MODULE__, &put_in(&1.script[label], what))
  def continue_mode(mode), do: Agent.update(__MODULE__, &%{&1 | continue: mode})

  @doc "Pay `value` of an incoming payment, as the network would: mutates the receiver's side."
  def receive_money(id, value) do
    Agent.update(__MODULE__, fn s ->
      update_in(s.incoming[id], fn ip ->
        got = String.to_integer(ip["receivedAmount"]["value"]) + value
        put_in(ip["receivedAmount"]["value"], Integer.to_string(got))
      end)
    end)
  end

  @doc "Mark `value` of an outgoing payment as sent, as the payer's node would report it."
  def send_money(url, value) do
    Agent.update(__MODULE__, fn s ->
      put_in(s.outgoing[url]["sentAmount"]["value"], Integer.to_string(value))
    end)
  end

  def expire(id), do: Agent.update(__MODULE__, &put_in(&1.incoming[id]["_expired"], true))

  @doc "The interaction values the adapter stored for a grant, for building the callback."
  def interaction(auth_url) do
    Agent.get(__MODULE__, fn s ->
      Enum.find_value(s.grants, fn {_, g} -> g.url == auth_url && g end)
    end)
  end

  def last_grant, do: state().grants |> Map.values() |> Enum.max_by(& &1.n, fn -> nil end)

  # --- the Req adapter ------------------------------------------------------------------------

  def run(%Req.Request{} = request) do
    uri = request.url
    body = request.body && request.body |> IO.iodata_to_binary() |> decode()
    method = request.method
    path = uri.path
    host = uri.host
    query = URI.decode_query(uri.query || "")

    Agent.update(__MODULE__, fn s ->
      %{s | log: [%{method: method, host: host, path: path, body: body} | s.log]}
    end)

    {label, outcome} = route(method, host, path, query, body)

    scripted =
      Agent.get_and_update(__MODULE__, fn s ->
        {s.script[label], %{s | script: Map.delete(s.script, label)}}
      end)

    {status, payload} =
      case {scripted, outcome} do
        {{:fail, status, code}, _} ->
          {status, %{"error" => %{"code" => code, "description" => code}}}

        {_, {status, payload}} ->
          {status, payload}
      end

    date = Agent.get(__MODULE__, & &1.now) |> http_date()
    # The adapter reads the provider's clock from the last response's Date header, which its
    # transport module leaves in the process dictionary; the fake does the same.
    Process.put(:op_last_date, date)

    resp = %Req.Response{
      status: status,
      headers: %{
        "content-type" => ["application/json"],
        "date" => [date]
      },
      body: Jason.encode!(payload)
    }

    {request, resp}
  end

  defp decode(""), do: nil
  defp decode(text), do: Jason.decode!(text)

  defp http_date(%DateTime{} = t), do: Calendar.strftime(t, "%a, %d %b %Y %H:%M:%S GMT")

  defp wallet(host) do
    {id, name} = if host == "payer.example", do: {@payer, "payer"}, else: {@receiver, "receiver"}

    %{
      "id" => id,
      "publicName" => name,
      "assetCode" => "USD",
      "assetScale" => 9,
      "authServer" => "https://#{host}/gnap",
      "resourceServer" => "https://#{host}"
    }
  end

  defp amount(v), do: %{"value" => to_string(v), "assetCode" => "USD", "assetScale" => 9}
  defp now, do: Agent.get(__MODULE__, & &1.now)
  defp iso(t), do: t |> DateTime.truncate(:millisecond) |> DateTime.to_iso8601()

  defp next(prefix) do
    n = Agent.get_and_update(__MODULE__, fn s -> {s.n + 1, %{s | n: s.n + 1}} end)
    {n, "#{prefix}-#{n}"}
  end

  # --- routes ---------------------------------------------------------------------------------

  defp route(:get, host, "/pay/usd", _, _), do: {"wallet", {200, wallet(host)}}

  # A second wallet address on the same node and resource server, as a Dassie node serves one
  # per asset (`/pay/xrp` beside `/pay/dsusd`).
  defp route(:get, host, "/pay/xrp", _, _),
    do:
      {"wallet",
       {200, Map.merge(wallet(host), %{"id" => "https://#{host}/pay/xrp", "assetCode" => "XRP"})}}

  defp route(:post, host, "/gnap", _, %{"access_token" => %{"access" => access}} = body) do
    types = Enum.map(access, & &1["type"])

    cond do
      body["interact"] != nil ->
        {n, id} = next("grant")
        finish = get_in(body, ["interact", "finish"])

        Agent.update(__MODULE__, fn s ->
          g = %{
            n: n,
            url: "https://#{host}/gnap/interact/#{id}",
            client_nonce: finish["nonce"],
            server_nonce: "server-nonce-#{n}",
            finish_uri: finish["uri"],
            continue: "https://#{host}/gnap/continue/#{id}",
            access: access,
            grant_endpoint: "https://#{host}/gnap"
          }

          put_in(s.grants[id], g)
        end)

        g = Agent.get(__MODULE__, & &1.grants[id])

        {"grant(outgoing)",
         {200,
          %{
            "interact" => %{"redirect" => g.url, "finish" => g.server_nonce},
            "continue" => %{
              "access_token" => %{"value" => "continue-secret"},
              "uri" => g.continue,
              "wait" => 5
            }
          }}}

      types == ["incoming-payment"] ->
        {"grant(incoming)", {200, token_answer(host, access)}}

      types == ["quote"] ->
        {"grant(quote)", {200, token_answer(host, access)}}

      true ->
        {"grant", {400, %{"error" => %{"code" => "invalid_request"}}}}
    end
  end

  defp route(:post, host, "/gnap/continue/" <> id, _, _) do
    g = Agent.get(__MODULE__, & &1.grants[id])
    mode = Agent.get(__MODULE__, & &1.continue)

    case mode do
      :approve ->
        {"continue", {200, token_answer(host, g.access)}}

      :pending ->
        {"continue",
         {200,
          %{
            "continue" => %{
              "access_token" => %{"value" => "continue-secret"},
              "uri" => g.continue,
              "wait" => 7
            }
          }}}

      :denied ->
        {"continue", {401, %{"error" => %{"code" => "user_denied"}}}}

      :lapsed ->
        {"continue", {404, %{"error" => %{"code" => "request_denied"}}}}

      # Dassie's answer to a wrong reference or a second continuation (`consent.rs`).
      :invalid ->
        {"continue", {401, %{"error" => %{"code" => "invalid_continuation"}}}}
    end
  end

  defp route(:post, host, "/incoming-payments", _, body) do
    {_, id} = next("ip")
    url = "https://#{host}/incoming-payments/#{id}"

    ip = %{
      "id" => url,
      "walletAddress" => body["walletAddress"],
      "completed" => false,
      "incomingAmount" => body["incomingAmount"],
      "receivedAmount" => amount(0),
      "metadata" => body["metadata"],
      "createdAt" => iso(now()),
      "expiresAt" => body["expiresAt"]
    }

    Agent.update(__MODULE__, &put_in(&1.incoming[url], ip))
    {"incoming.create", {201, with_methods(ip)}}
  end

  defp route(:get, host, "/incoming-payments/" <> id, _, _) do
    url = "https://#{host}/incoming-payments/#{id}"

    case Agent.get(__MODULE__, & &1.incoming[url]) do
      nil -> {"incoming.get", {404, %{"error" => %{"code" => "not_found"}}}}
      ip -> {"incoming.get", {200, with_methods(ip)}}
    end
  end

  # Newest first, a page at a time: `first` items after the `cursor` (an item's id), as the
  # Open Payments list does.
  defp route(:get, host, "/incoming-payments", query, _) do
    all =
      Agent.get(__MODULE__, & &1.incoming)
      |> Map.values()
      |> Enum.filter(&String.starts_with?(&1["id"], "https://#{host}/"))
      |> Enum.sort_by(&{&1["createdAt"], &1["id"]}, :desc)
      |> Enum.map(&Map.drop(&1, ["_expired", "methods"]))

    first = String.to_integer(query["first"] || "20")

    rest =
      case query["cursor"] do
        nil -> all
        cursor -> all |> Enum.drop_while(&(&1["id"] != cursor)) |> Enum.drop(1)
      end

    page = Enum.take(rest, first)
    more? = length(rest) > first

    pagination =
      %{"hasNextPage" => more?, "hasPreviousPage" => query["cursor"] != nil}
      |> then(
        &if(page == [],
          do: &1,
          else:
            Map.merge(&1, %{
              "startCursor" => hd(page)["id"],
              "endCursor" => List.last(page)["id"]
            })
        )
      )

    {"incoming.list", {200, %{"result" => page, "pagination" => pagination}}}
  end

  defp route(:post, host, "/incoming-payments/" <> rest, _, _) do
    url = "https://#{host}/incoming-payments/" <> String.replace_suffix(rest, "/complete", "")

    case Agent.get(__MODULE__, & &1.incoming[url]) do
      nil ->
        {"incoming.complete", {404, %{"error" => %{"code" => "not_found"}}}}

      %{"_expired" => true} ->
        {"incoming.complete", {400, %{"error" => %{"code" => "expired"}}}}

      ip ->
        ip = Map.put(ip, "completed", true)
        Agent.update(__MODULE__, &put_in(&1.incoming[url], ip))
        {"incoming.complete", {200, Map.delete(ip, "_expired")}}
    end
  end

  defp route(:post, host, "/quotes", _, body) do
    {_, id} = next("q")
    want = String.to_integer(body["receiveAmount"]["value"])
    debit = div(want * 101, 100)

    q = %{
      "id" => "https://#{host}/quotes/#{id}",
      "walletAddress" => body["walletAddress"],
      "receiver" => body["receiver"],
      "method" => "ilp",
      "receiveAmount" => body["receiveAmount"],
      "debitAmount" => amount(debit),
      "createdAt" => iso(now()),
      "expiresAt" => iso(DateTime.add(now(), 300))
    }

    Agent.update(__MODULE__, &put_in(&1.quotes[q["id"]], q))
    {"quote", {201, q}}
  end

  defp route(:post, host, "/outgoing-payments", _, body) do
    {_, id} = next("op")
    q = Agent.get(__MODULE__, & &1.quotes[body["quoteId"]])
    url = "https://#{host}/outgoing-payments/#{id}"

    op = %{
      "id" => url,
      "walletAddress" => body["walletAddress"],
      "quoteId" => q["id"],
      "receiver" => q["receiver"],
      "receiveAmount" => q["receiveAmount"],
      "debitAmount" => q["debitAmount"],
      "sentAmount" => amount(0),
      "failed" => false,
      "createdAt" => iso(now())
    }

    Agent.update(__MODULE__, &put_in(&1.outgoing[url], op))
    {"outgoing.create", {201, op}}
  end

  defp route(:get, host, "/outgoing-payments/" <> id, _, _) do
    url = "https://#{host}/outgoing-payments/#{id}"
    {"outgoing.get", {200, Agent.get(__MODULE__, & &1.outgoing[url])}}
  end

  defp route(method, host, path, _, _),
    do: {"unrouted", {404, %{"error" => %{"code" => "no route #{method} #{host}#{path}"}}}}

  defp token_answer(host, access) do
    {n, id} = next("tok")

    %{
      "access_token" => %{
        "value" => "token-secret-#{n}",
        "manage" => "https://#{host}/gnap/token/#{id}",
        "expires_in" => 3600,
        "access" => access
      },
      "continue" => %{
        "access_token" => %{"value" => "continue-secret"},
        "uri" => "https://#{host}/gnap/continue/#{id}"
      }
    }
  end

  # A read of an incoming payment that can still be paid carries `methods`; one that cannot
  # (expired, completed) does not (source: observed, see the moduledoc).
  defp with_methods(%{"_expired" => true} = ip),
    do: ip |> Map.delete("_expired") |> Map.put("methods", [])

  defp with_methods(%{"completed" => true} = ip), do: Map.put(ip, "methods", [])

  defp with_methods(ip),
    do:
      Map.put(ip, "methods", [
        %{"type" => "ilp", "ilpAddress" => "test.fake.receiver", "sharedSecret" => "fake-secret"}
      ])
end
