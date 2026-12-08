defmodule Orchestrator.Provider.Mock do
  @moduledoc """
  A mock payment provider adapter that follows the adapter contract (`notes/adapter-contract.md`)
  against an in-memory provider with a clock of its own. It stands in for a Dassie node in tests
  and in fixture replays; no network is involved.

  What it models (each a design choice, following the contract's description of Dassie):

  - Incoming payments on known wallet addresses, each with an incoming amount, a cumulative
    received amount, an expiry and a completion time. Status is derived by the contract's rules in
    order (§4): not found, completed (reached the amount or closed early), expired (judged on the
    **provider's** clock: `expiryBasis: "provider_signal"`), receiving, open.
  - An incoming payment that received nothing is gone seven days after it completed or expired
    (the contract's retention rule); one that received anything is kept.
  - The URL of a request created for an attempt is `<wallet origin>/incoming-payments/<attemptId>`
    (as `notes/fixtures.md` describes for simulated reads).
  - Every read and list item is also emitted as a `receivingRequest.observed` event, so the
    orchestrator sees each observation at least twice (contract §8: at least once, in any order).
  - Payer-side operations act on the same in-memory payments; consent and payment outcomes can be
    scripted.

  Every message that crosses the boundary (request, result, error, event) is kept, in order, as the
  contract's JSON, for `messages/1`; a test validates them against the schema.

  Test controls (not part of the contract): `set_clock/2`, `advance/2`, `script_create/2`,
  `script_consent/2`, `script_payment/2`, `pay/3`, `set_received/3`, `force_expire/2`,
  `close_by_owner/2`, `foreign_payment/4`, `created_urls/1`.
  """

  use GenServer
  @behaviour Orchestrator.Provider

  alias Orchestrator.Provider, as: P

  @max_expiry 7 * 24 * 3600
  @default_expiry 24 * 3600
  @retention 7 * 24 * 3600
  @consent_lifetime 600

  # --- life cycle and controls ------------------------------------------------------------------

  @doc """
  Options: `:clock` (DateTime), `:wallets` (list of `{address, asset_code, asset_scale}`),
  `:payer_wallets` (list of addresses), `:list` (`"own"`, `"all"` or `"none"`, default `"own"`).
  """
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

  def provider(pid), do: {__MODULE__, pid}

  def set_clock(pid, %DateTime{} = t), do: GenServer.call(pid, {:control, :set_clock, t})
  def advance(pid, seconds), do: GenServer.call(pid, {:control, :advance, seconds})
  def now(pid), do: GenServer.call(pid, {:control, :now, nil})

  @doc "The answer to the next `createReceivingRequest`: `:ok`, `{:refuse, code}`, `{:lost, code}` (created, answer lost) or `{:unknown, code}` (not created, answer lost)."
  def script_create(pid, outcome), do: GenServer.call(pid, {:control, :script_create, outcome})
  @doc "The payer's answer to the next consent: `:approve`, `:deny` or `:lapse`."
  def script_consent(pid, outcome), do: GenServer.call(pid, {:control, :script_consent, outcome})
  @doc "What the next submitted payment does: `:full`, `{:partial, amount}` or `:fail`."
  def script_payment(pid, outcome), do: GenServer.call(pid, {:control, :script_payment, outcome})

  @doc "A payer pays `amount` into the request from any wallet; refused unless the request is open."
  def pay(pid, url, amount), do: GenServer.call(pid, {:control, :pay, {url, amount}})
  @doc "Sets the cumulative received amount (only upward), as a replayed read says it is."
  def set_received(pid, url, level),
    do: GenServer.call(pid, {:control, :set_received, {url, level}})

  def force_expire(pid, url), do: GenServer.call(pid, {:control, :force_expire, url})
  def close_by_owner(pid, url), do: GenServer.call(pid, {:control, :close_by_owner, url})

  @doc "An incoming payment on `wallet` that no client of the orchestrator created (unmatched)."
  def foreign_payment(pid, wallet, url, received),
    do: GenServer.call(pid, {:control, :foreign, {wallet, url, received}})

  @doc "Every URL created through `createReceivingRequest`, in order."
  def created_urls(pid), do: GenServer.call(pid, {:control, :created_urls, nil})
  @doc "Every message that crossed the boundary, oldest first, as the contract's JSON."
  def messages(pid), do: GenServer.call(pid, {:control, :messages, nil})

  # --- the contract -----------------------------------------------------------------------------

  for fun <- [
        :get_capabilities,
        :create_receiving_request,
        :read_receiving_request,
        :list_receiving_requests,
        :close_receiving_request,
        :authorise_payment,
        :continue_authorisation,
        :submit_payment,
        :read_payment,
        :cancel_authorisation
      ] do
    @impl true
    def unquote(fun)(pid, input), do: GenServer.call(pid, {:op, unquote(fun), input})
  end

  @impl true
  def drain_events(pid), do: GenServer.call(pid, :drain_events)

  # --- server -----------------------------------------------------------------------------------

  @impl true
  def init(opts) do
    {:ok,
     %{
       clock: Keyword.fetch!(opts, :clock) |> DateTime.truncate(:second),
       wallets:
         Map.new(Keyword.get(opts, :wallets, []), fn {a, code, scale} ->
           {a, %{code: code, scale: scale}}
         end),
       payer_wallets: MapSet.new(Keyword.get(opts, :payer_wallets, [])),
       list: Keyword.get(opts, :list, "own"),
       provider_time: Keyword.get(opts, :provider_time, true),
       payments: %{},
       created: [],
       seq: 0,
       scripts: %{create: [], consent: [], payment: []},
       auths: %{},
       outgoing: %{},
       events: [],
       log: []
     }}
  end

  @impl true
  def handle_call(:drain_events, _from, s),
    do: {:reply, Enum.reverse(s.events), %{s | events: []}}

  def handle_call({:control, what, arg}, _from, s) do
    {reply, s} = control(what, arg, s)
    {:reply, reply, s}
  end

  def handle_call({:op, fun, input}, _from, s) do
    {rid, s} = next_id(s, "r")
    s = record(s, P.request(rid, fun, input))
    {answer, s} = op(fun, input, s)

    message =
      case answer do
        {:ok, output} -> P.result(rid, fun, output)
        {:error, error} -> P.error(rid, fun, error)
      end

    {:reply, answer, record(s, message)}
  end

  defp control(:set_clock, t, s), do: {:ok, %{s | clock: DateTime.truncate(t, :second)}}
  defp control(:advance, n, s), do: {:ok, %{s | clock: DateTime.add(s.clock, n)}}
  defp control(:now, _, s), do: {s.clock, s}

  defp control(kind, outcome, s)
       when kind in [:script_create, :script_consent, :script_payment] do
    key = %{script_create: :create, script_consent: :consent, script_payment: :payment}[kind]
    {:ok, update_in(s.scripts[key], &(&1 ++ [outcome]))}
  end

  defp control(:pay, {url, amount}, s) do
    case Map.get(s.payments, url) do
      nil ->
        {{:error, :not_found}, s}

      ip ->
        if open?(ip, s.clock), do: {:ok, credit(s, url, amount)}, else: {{:error, :not_open}, s}
    end
  end

  defp control(:set_received, {url, level}, s) do
    case Map.get(s.payments, url) do
      nil ->
        {{:error, :not_found}, s}

      ip ->
        ip = %{ip | received: max(ip.received, level)}
        ip = if ip.incoming && ip.received >= ip.incoming, do: complete(ip, s.clock), else: ip
        {:ok, put_in(s.payments[url], ip)}
    end
  end

  defp control(:force_expire, url, s) do
    case Map.get(s.payments, url) do
      nil -> {{:error, :not_found}, s}
      ip -> {:ok, put_in(s.payments[url], %{ip | expires_at: DateTime.add(s.clock, -1)})}
    end
  end

  defp control(:close_by_owner, url, s) do
    case Map.get(s.payments, url) do
      nil -> {{:error, :not_found}, s}
      ip -> {:ok, put_in(s.payments[url], complete(ip, s.clock))}
    end
  end

  defp control(:foreign, {wallet, url, received}, s) do
    {n, s} = bump(s)

    ip = %{
      url: url,
      wallet: wallet,
      attempt_id: nil,
      incoming: nil,
      received: received,
      created_at: s.clock,
      expires_at: DateTime.add(s.clock, @default_expiry),
      completed_at: nil,
      foreign: true,
      seq: n
    }

    {:ok, put_in(s.payments[url], ip)}
  end

  defp control(:created_urls, _, s), do: {Enum.reverse(s.created), s}
  defp control(:messages, _, s), do: {Enum.reverse(s.log), s}

  # --- operations -------------------------------------------------------------------------------

  defp op(:get_capabilities, %{"walletAddress" => w}, s) do
    if Map.has_key?(s.wallets, w) or MapSet.member?(s.payer_wallets, w) do
      {{:ok,
        %{
          "capabilities" => %{
            "provider" => "mock",
            "maxExpirySeconds" => @max_expiry,
            "defaultExpirySeconds" => @default_expiry,
            "list" => s.list,
            "close" => true,
            "cancelAuthorisation" => true,
            "metadataMaxBytes" => 4096,
            "expirySignal" => "provider_signal",
            "payerApproval" => "redirect"
          }
        }}, s}
    else
      {err("wallet_address_unknown", "no such wallet address", 404), s}
    end
  end

  defp op(:create_receiving_request, input, s) do
    %{"attemptId" => aid, "walletAddress" => w, "incomingAmount" => amt, "expiresAt" => exp} =
      input

    {:ok, expires_at, _} = DateTime.from_iso8601(exp)
    asset = Map.get(s.wallets, w)

    cond do
      asset == nil ->
        {err("wallet_address_unknown", "no such wallet address", 404), s}

      amt["assetCode"] != asset.code or amt["assetScale"] != asset.scale ->
        {err("invalid_input", "amount is not in the wallet address's asset"), s}

      DateTime.compare(expires_at, s.clock) != :gt or
          DateTime.diff(expires_at, s.clock) > @max_expiry ->
        {err("expiry_out_of_range", "expiresAt is in the past or too far ahead"), s}

      true ->
        {outcome, s} = pop(s, :create, :ok)
        create(outcome, aid, w, String.to_integer(amt["value"]), expires_at, s)
    end
  end

  defp op(:read_receiving_request, %{"url" => url}, s) do
    case visible(s, url) do
      nil -> observed(s, not_found(url, s.clock))
      ip -> observed(s, observation(ip, "read", s), "read")
    end
  end

  defp op(:list_receiving_requests, %{"walletAddress" => w} = input, s) do
    if s.list == "none" do
      {err("unsupported", "this provider does not list"), s}
    else
      offset = String.to_integer(Map.get(input, "cursor", "0"))
      limit = Map.get(input, "limit", 20)

      all =
        s.payments
        |> Map.values()
        |> Enum.filter(&(&1.wallet == w and visible(s, &1.url) != nil))
        |> Enum.filter(&(s.list == "all" or not &1.foreign))
        |> Enum.filter(&(input["attemptId"] == nil or &1.attempt_id == input["attemptId"]))
        |> Enum.sort_by(&{DateTime.to_unix(&1.created_at), &1.seq}, :desc)

      page = all |> Enum.drop(offset) |> Enum.take(limit)
      items = Enum.map(page, &observation(&1, "list", s))
      next = if offset + limit < length(all), do: Integer.to_string(offset + limit), else: nil
      s = Enum.reduce(items, s, &emit(&2, "receivingRequest.observed", %{"observation" => &1}))
      # The provider's own clock at the answer (contract §5.3, `providerTime`), unless the mock
      # was started with `provider_time: false`.
      out = %{"scope" => s.list, "items" => items, "nextCursor" => next}
      out = if s.provider_time, do: Map.put(out, "providerTime", P.time(s.clock)), else: out
      {{:ok, out}, s}
    end
  end

  defp op(:close_receiving_request, %{"url" => url}, s) do
    case visible(s, url) do
      nil ->
        {err("not_found", "no such incoming payment", 404), s}

      ip ->
        cond do
          ip.completed_at != nil ->
            {{:ok, %{"observation" => observation(ip, "close", s)}}, s}

          not open?(ip, s.clock) ->
            # The provider refuses to complete an expired payment; the adapter reads it instead.
            {{:ok, %{"observation" => observation(ip, "read", s)}}, s}

          true ->
            ip = complete(ip, s.clock)
            s = put_in(s.payments[url], ip)
            {{:ok, %{"observation" => observation(ip, "close", s)}}, s}
        end
    end
  end

  defp op(:authorise_payment, input, s) do
    %{"attemptId" => aid, "payerWalletAddress" => payer} = input

    if MapSet.member?(s.payer_wallets, payer) do
      {id, s} = next_id(s, "auth")

      auth = %{
        attempt_id: aid,
        payer: payer,
        receiver: input["receivingRequestUrl"],
        receive_amount: input["receiveAmount"],
        status: :pending
      }

      out = %{
        "authorisationId" => id,
        "status" => "consent_required",
        "interactionUrl" => origin(payer) <> "/gnap/interact/" <> id,
        "consentExpiresAt" => P.time(DateTime.add(s.clock, @consent_lifetime))
      }

      s = put_in(s.auths[id], auth)

      s =
        emit(s, "payer.consentRequired", %{
          "attemptId" => aid,
          "authorisationId" => id,
          "interactionUrl" => out["interactionUrl"],
          "consentExpiresAt" => out["consentExpiresAt"]
        })

      {{:ok, out}, s}
    else
      {err("wallet_address_unknown", "no such payer wallet address", 404), s}
    end
  end

  defp op(:continue_authorisation, %{"authorisationId" => id}, s) do
    case Map.get(s.auths, id) do
      nil ->
        {err("not_found", "no such authorisation", 404), s}

      auth ->
        {outcome, s} = pop(s, :consent, :approve)
        {status, answer} = consent(outcome, id)
        s = put_in(s.auths[id], %{auth | status: status})
        s = emit(s, "payer.authorisationChanged", auth_data(auth, id, Atom.to_string(status)))
        {answer, s}
    end
  end

  defp op(:submit_payment, %{"authorisationId" => id} = input, s) do
    auth = Map.get(s.auths, id)
    max = input["maxDebitAmount"]

    cond do
      auth == nil or auth.status != :approved ->
        {err("consent_lapsed", "no approved authorisation"), s}

      max && String.to_integer(max["value"]) < String.to_integer(auth.receive_amount["value"]) ->
        {err("quote_exceeds_limit", "the quote debits more than maxDebitAmount"), s}

      true ->
        submit(auth, id, s)
    end
  end

  defp op(:read_payment, %{"url" => url}, s) do
    case Map.get(s.outgoing, url) do
      nil -> {err("not_found", "no such outgoing payment", 404), s}
      op -> {{:ok, %{"outgoingPayment" => %{op | "observedAt" => P.time(s.clock)}}}, s}
    end
  end

  defp op(:cancel_authorisation, %{"authorisationId" => id}, s) do
    case Map.get(s.auths, id) do
      nil ->
        {err("not_found", "no such authorisation", 404), s}

      auth ->
        s = put_in(s.auths[id], %{auth | status: :cancelled})
        s = emit(s, "payer.authorisationChanged", auth_data(auth, id, "cancelled"))
        {{:ok, %{"authorisationId" => id, "cancelled" => true}}, s}
    end
  end

  # --- helpers ----------------------------------------------------------------------------------

  defp create(outcome, aid, wallet, amount, expires_at, s) do
    case outcome do
      {:refuse, "rate_limited"} ->
        {err("rate_limited", "slow down", 429, true), s}

      {:refuse, code} ->
        {err(code, "refused"), s}

      {:unknown, code} ->
        {err(code, "no complete answer", nil, true, "unknown"), s}

      _ ->
        {n, s} = bump(s)
        base = origin(wallet) <> "/incoming-payments/" <> aid
        url = if Map.has_key?(s.payments, base), do: "#{base}-#{n}", else: base

        ip = %{
          url: url,
          wallet: wallet,
          attempt_id: aid,
          incoming: amount,
          received: 0,
          created_at: s.clock,
          expires_at: DateTime.truncate(expires_at, :second),
          completed_at: nil,
          foreign: false,
          seq: n
        }

        s = %{s | payments: Map.put(s.payments, url, ip), created: [url | s.created]}

        case outcome do
          {:lost, code} -> {err(code, "no complete answer", nil, true, "unknown"), s}
          :ok -> {{:ok, %{"observation" => observation(ip, "create", s)}}, s}
        end
    end
  end

  defp consent(:approve, id),
    do: {:approved, {:ok, %{"authorisationId" => id, "status" => "approved"}}}

  defp consent(:deny, _id), do: {:denied, err("consent_denied", "the payer declined")}
  defp consent(:lapse, _id), do: {:lapsed, err("consent_lapsed", "consent was not given in time")}

  defp submit(auth, id, s) do
    {outcome, s} = pop(s, :payment, :full)
    want = String.to_integer(auth.receive_amount["value"])
    ip = visible(s, auth.receiver)
    payable? = ip != nil and open?(ip, s.clock)

    sent =
      case {payable?, outcome} do
        {false, _} -> 0
        {true, :full} -> want
        {true, {:partial, n}} -> min(n, want)
        {true, :fail} -> 0
      end

    s = if sent > 0, do: credit(s, auth.receiver, sent), else: s
    state = if sent == want, do: "sent", else: "failed"
    {n, s} = bump(s)
    a = auth.receive_amount
    amt = fn v -> %{a | "value" => Integer.to_string(v)} end

    op = %{
      "url" => origin(auth.payer) <> "/outgoing-payments/op-#{n}",
      "receiver" => auth.receiver,
      "state" => state,
      "debitAmount" => a,
      "receiveAmount" => a,
      "sentAmount" => amt.(sent),
      "observedAt" => P.time(s.clock)
    }

    outcome =
      cond do
        state == "sent" -> "sent"
        sent == 0 -> "definite_failure"
        true -> "unknown"
      end

    s = put_in(s.outgoing[op["url"]], op)

    s =
      emit(s, "payer.paymentChanged", %{
        "attemptId" => auth.attempt_id,
        "authorisationId" => id,
        "outgoingPayment" => op,
        "payerOutcome" => outcome
      })

    {{:ok, %{"outgoingPayment" => op}}, s}
  end

  defp auth_data(auth, id, status),
    do: %{"attemptId" => auth.attempt_id, "authorisationId" => id, "status" => status}

  defp credit(s, url, amount) do
    ip = Map.fetch!(s.payments, url)
    ip = %{ip | received: ip.received + amount}
    ip = if ip.incoming && ip.received >= ip.incoming, do: complete(ip, s.clock), else: ip
    put_in(s.payments[url], ip)
  end

  defp complete(%{completed_at: nil} = ip, now), do: %{ip | completed_at: now}
  defp complete(ip, _now), do: ip

  defp open?(ip, now), do: ip.completed_at == nil and DateTime.compare(now, ip.expires_at) == :lt

  defp ended_at(ip, now) do
    cond do
      ip.completed_at -> ip.completed_at
      DateTime.compare(now, ip.expires_at) != :lt -> ip.expires_at
      true -> nil
    end
  end

  # Gone: received nothing and ended at least seven days ago (the retention rule).
  defp visible(s, url) do
    with %{} = ip <- Map.get(s.payments, url) do
      end_at = ended_at(ip, s.clock)

      if ip.received == 0 and end_at != nil and DateTime.diff(s.clock, end_at) >= @retention,
        do: nil,
        else: ip
    end
  end

  defp status(ip, now) do
    cond do
      ip.completed_at != nil or (ip.incoming != nil and ip.received >= ip.incoming) -> "completed"
      DateTime.compare(now, ip.expires_at) != :lt -> "expired"
      ip.received > 0 -> "receiving"
      true -> "open"
    end
  end

  defp observation(ip, source, s) do
    asset = asset_of(s, ip.wallet)
    status = status(ip, s.clock)

    completion =
      cond do
        status != "completed" -> nil
        ip.incoming != nil and ip.received >= ip.incoming -> "reached_amount"
        true -> "closed_early"
      end

    %{
      "url" => ip.url,
      "status" => status,
      "observedAt" => P.time(s.clock),
      "walletAddress" => ip.wallet,
      "attemptId" => ip.attempt_id,
      "incomingAmount" => ip.incoming && P.amount(ip.incoming, asset),
      "receivedAmount" => P.amount(ip.received, asset),
      "completed" => status == "completed",
      "completion" => completion,
      "expiresAt" => P.time(ip.expires_at),
      "createdAt" => P.time(ip.created_at),
      "expiryBasis" => "provider_signal",
      "source" => source
    }
  end

  defp not_found(url, now),
    do: %{"url" => url, "status" => "not_found", "observedAt" => P.time(now)}

  defp observed(s, obs, _source \\ nil) do
    s = emit(s, "receivingRequest.observed", %{"observation" => obs})
    {{:ok, %{"observation" => obs}}, s}
  end

  defp asset_of(s, wallet), do: Map.get(s.wallets, wallet, %{code: "XXX", scale: 9})

  defp origin(url) do
    u = URI.parse(url)
    "#{u.scheme}://#{u.host}" <> if(u.port in [nil, 80, 443], do: "", else: ":#{u.port}")
  end

  defp err(code, message, http \\ nil, retriable \\ false, outcome \\ "none") do
    e = %{"code" => code, "outcome" => outcome, "retriable" => retriable, "message" => message}
    {:error, if(http, do: Map.put(e, "httpStatus", http), else: e)}
  end

  defp pop(s, key, default) do
    case s.scripts[key] do
      [x | rest] -> {x, put_in(s.scripts[key], rest)}
      [] -> {default, s}
    end
  end

  defp bump(s), do: {s.seq + 1, %{s | seq: s.seq + 1}}

  defp next_id(s, prefix) do
    {n, s} = bump(s)
    {"#{prefix}-" <> String.pad_leading(Integer.to_string(n), 6, "0"), s}
  end

  defp emit(s, type, data) do
    {id, s} = next_id(s, "e")
    e = P.event(id, type, s.clock, data)
    %{s | events: [e | s.events], log: [e | s.log]}
  end

  defp record(s, message), do: %{s | log: [message | s.log]}
end
