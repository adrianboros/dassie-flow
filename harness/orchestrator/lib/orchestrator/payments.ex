defmodule Orchestrator.Payments do
  @moduledoc """
  The orchestrator's acts that involve the provider: opening a collection, starting an attempt,
  reconciling, resolving a lost creation, applying events, giving up an attempt and sending
  reminders. Each calls the adapter (`Orchestrator.Provider`) outside the store and applies the
  answer to the ledger through `Orchestrator.Store`, one atomic step at a time.
  """

  import Orchestrator.PlantedFault

  alias Orchestrator.Domain.{Collection, Ledger, PaymentAttempt}
  alias Orchestrator.{Provider, Store}

  @doc """
  draft → open, after reading the adapter's capabilities for every collector wallet: a collection
  whose wallets do not answer is refused (adapter contract §3).
  """
  def open_collection(server, cid, %DateTime{} = at) do
    provider = Store.provider(server)
    c = Store.read(server, &Map.fetch!(&1.collections, cid))

    caps =
      c
      |> Collection.current_wallets()
      |> Map.values()
      |> Enum.map(&{&1, Provider.call(provider, :get_capabilities, %{"walletAddress" => &1})})

    case Enum.find(caps, &match?({_, {:error, _}}, &1)) do
      {w, {:error, e}} ->
        {:error, {:capabilities, w, e}}

      nil ->
        caps = Map.new(caps, fn {w, {:ok, %{"capabilities" => c}}} -> {w, c} end)

        Store.transact(server, fn l ->
          with {:ok, l} <- Ledger.open_collection(l, cid, at) do
            {:ok, put_in(l.collections[cid].capabilities, caps)}
          end
        end)
    end
  end

  @doc """
  Starts an attempt: records it in `created` (atomically refusing a second active one), then asks
  the adapter to create the incoming payment and applies its answer.

  Options: `:attempt_id`, `:at` (DateTime, required), `:expires_at` (required), `:by`, `:leg`,
  `:amount` (`:outstanding` or `:due_now`), `:today`.
  Returns `{:ok, attempt}` (in whatever state the answer left it) or `{:error, reason}`.
  """
  def start_attempt(server, oid, opts) do
    leg = Keyword.get(opts, :leg)
    at = Keyword.fetch!(opts, :at)

    attrs = %{
      id: Keyword.get_lazy(opts, :attempt_id, fn -> "att-" <> random_id() end),
      at: at,
      expires_at: Keyword.fetch!(opts, :expires_at),
      by: Keyword.get(opts, :by),
      amount: Keyword.get(opts, :amount, :outstanding),
      today: Keyword.get(opts, :today, Orchestrator.Domain.Ledger.utc_date(at))
    }

    planted :p5_create_before_row do
      create_before_row(server, oid, leg, attrs)
    else
      with {:ok, %PaymentAttempt{} = a} <- reserve(server, oid, leg, attrs) do
        create_incoming_payment(server, a)
      end
    end
  end

  # The attempt row first, atomically refusing a second active one (P4, P5).
  defp reserve(server, oid, leg, attrs) do
    planted :p4_check_then_insert do
      case Store.read(server, &Ledger.active_attempt(&1, oid, leg)) do
        nil ->
          Process.sleep(1)
          Store.transact(server, &Ledger.insert_attempt_unchecked(&1, oid, leg, attrs))

        a ->
          {:error, {:active_attempt, a.id, a.url}}
      end
    else
      Store.transact(server, &Ledger.reserve_attempt(&1, oid, leg, attrs))
    end
  end

  if Orchestrator.PlantedFault.enabled?() do
    # Test-only, the alternative P5 planted fault: the incoming payment is created before the
    # attempt row, so a refused reservation leaves a request that no attempt references.
    defp create_before_row(server, oid, leg, attrs) do
      l = Store.ledger(server)
      o = Map.fetch!(l.obligations, oid)
      c = Map.fetch!(l.collections, o.collection_id)

      input = %{
        "attemptId" => attrs.id,
        "walletAddress" => Collection.wallet_of_record(c, leg),
        "incomingAmount" =>
          Provider.amount(
            Orchestrator.Domain.Totals.outstanding(l, o, leg),
            %{code: c.asset.code, scale: c.asset.scale}
          ),
        "expiresAt" => Provider.time(attrs.expires_at)
      }

      created =
        case Provider.call(Store.provider(server), :create_receiving_request, input) do
          {:ok, %{"observation" => obs}} -> {:ok, obs}
          {:error, _} = e -> e
        end

      with {:ok, %PaymentAttempt{} = a} <-
             Store.transact(server, &Ledger.reserve_attempt(&1, oid, leg, attrs)),
           :ok <- Store.transact(server, &Ledger.record_creation_result(&1, a.id, created)) do
        {:ok, Store.read(server, &Map.fetch!(&1.attempts, a.id))}
      end
    end
  end

  defp create_incoming_payment(server, a) do
    c = Store.read(server, &Map.fetch!(&1.collections, a.collection_id))

    input = %{
      "attemptId" => a.id,
      "walletAddress" => a.wallet_address,
      "incomingAmount" =>
        Provider.amount(a.requested, %{code: c.asset.code, scale: c.asset.scale}),
      "expiresAt" => Provider.time(a.expires_at)
    }

    result =
      case Provider.call(Store.provider(server), :create_receiving_request, input) do
        {:ok, %{"observation" => obs}} -> {:ok, obs}
        {:error, _} = e -> e
      end

    with :ok <- Store.transact(server, &Ledger.record_creation_result(&1, a.id, result)) do
      {:ok, Store.read(server, &Map.fetch!(&1.attempts, a.id))}
    end
  end

  @doc "Reads one attempt's incoming payment and applies the observation. An error moves nothing."
  def reconcile_attempt(server, aid) do
    case Store.read(server, &Map.get(&1.attempts, aid)) do
      nil -> {:error, :attempt_not_found}
      a -> read_and_apply(server, a.url, aid)
    end
  end

  @doc "Reads one incoming payment by URL and applies the observation."
  def read_and_apply(server, url, aid \\ nil) do
    input = if aid, do: %{"url" => url, "attemptId" => aid}, else: %{"url" => url}

    case Provider.call(Store.provider(server), :read_receiving_request, input) do
      {:ok, %{"observation" => obs}} ->
        with :ok <- Store.transact(server, &Ledger.apply_observation(&1, obs)) do
          Orchestrator.NetworkView.note_observation(obs)
          Orchestrator.NetworkView.note_totals()
          {:ok, obs}
        end

      {:error, _} = e ->
        e
    end
  end

  @doc """
  Reconciles a collection: reads every incoming payment its attempts created, terminal ones
  included (P6, P8: closed collections too), then lists each collector wallet, if the adapter can,
  so that unmatched receipts are found (P19).
  """
  def reconcile_collection(server, cid) do
    l = Store.ledger(server)
    c = Map.fetch!(l.collections, cid)

    planted :p8_stop_reconciling_closed do
      if c.state == :closed, do: throw(:skip)
    else
      :ok
    end

    for a <- Map.values(l.attempts),
        a.collection_id == cid,
        a.url != nil,
        do: read_and_apply(server, a.url, a.id)

    # A creation whose outcome was lost holds its obligation in `created` until a list resolves
    # it (P22); without this no screen ever resolved one.
    for a <- Map.values(l.attempts),
        a.collection_id == cid,
        a.state == :created and a.creation == :unknown,
        do: resolve_lost_creation(server, a.id)

    for w <- Collection.wallets_of_record(c),
        Map.get(c.capabilities, w, %{"list" => "own"})["list"] != "none",
        do: list_and_apply(server, %{"walletAddress" => w})

    :ok
  catch
    :skip -> :ok
  end

  defp list_and_apply(server, input, acc \\ []) do
    case Provider.call(Store.provider(server), :list_receiving_requests, input) do
      {:ok, %{"items" => items, "nextCursor" => next}} ->
        Enum.each(items, fn obs ->
          if Store.transact(server, &Ledger.apply_observation(&1, obs)) == :ok,
            do: Orchestrator.NetworkView.note_observation(obs)
        end)

        Orchestrator.NetworkView.note_totals()
        acc = acc ++ items
        if next, do: list_and_apply(server, Map.put(input, "cursor", next), acc), else: {:ok, acc}

      {:error, _} = e ->
        e
    end
  end

  @doc """
  Resolves an attempt whose creation outcome is unknown, by listing the collector wallet's
  incoming payments that carry its identifier (P22). The list is judged by the provider's clock:
  the result's `providerTime` (adapter contract §5.3). Without it an empty list resolves nothing
  and the attempt stays `created`.
  """
  def resolve_lost_creation(server, aid) do
    a = Store.read(server, &Map.fetch!(&1.attempts, aid))

    case Provider.call(Store.provider(server), :list_receiving_requests, %{
           "walletAddress" => a.wallet_address,
           "attemptId" => aid
         }) do
      {:ok, %{"items" => items} = out} ->
        taken = provider_time(out["providerTime"])
        Store.transact(server, &Ledger.resolve_lost_creation(&1, aid, items, taken))

      {:error, _} = e ->
        e
    end
  end

  defp provider_time(nil), do: nil

  defp provider_time(s) do
    {:ok, t, _} = DateTime.from_iso8601(s)
    t
  end

  @doc "Applies every event the adapter has queued: observations as observations, payer events as permissions."
  def apply_events(server) do
    events = server |> Store.provider() |> Provider.drain_events()
    Enum.each(events, &apply_event(server, &1))

    # The network view's recorder is told after the harness has applied them, so the totals it
    # writes are the ones the harness holds (no-ops when the recorder is not running).
    Orchestrator.NetworkView.note_adapter_events(events)
    Orchestrator.NetworkView.note_totals()
    :ok
  end

  def apply_event(server, %{
        "event" => "receivingRequest.observed",
        "data" => %{"observation" => obs}
      }),
      do: Store.transact(server, &Ledger.apply_observation(&1, obs))

  def apply_event(server, %{"event" => "payer.authorisationChanged", "data" => d} = e) do
    case d["status"] do
      s when s in ["denied", "lapsed", "cancelled"] ->
        signal(server, d["attemptId"], String.to_existing_atom(s), e["occurredAt"])

      _ ->
        :ok
    end
  end

  def apply_event(server, %{"event" => "payer.paymentChanged", "data" => d} = e) do
    if d["payerOutcome"] == "definite_failure",
      do: signal(server, d["attemptId"], :definite_failure, e["occurredAt"]),
      else: :ok
  end

  def apply_event(_server, _event), do: :ok

  defp signal(server, aid, signal, at) do
    {:ok, at, _} = DateTime.from_iso8601(at)

    if Store.read(server, &Map.has_key?(&1.attempts, aid)),
      do: Store.transact(server, &Ledger.record_payer_signal(&1, aid, signal, at)),
      else: :ok
  end

  @doc """
  Gives up an `open` attempt on a payer-side failure: takes a fresh read, ends the attempt as
  `failed` only if a recorded payer signal and that read permit it, then closes the incoming
  payment and cancels the authorisation (adapter contract §9). Returns `{:ok, :failed}` or
  `{:ok, {:not_failed, reason}}`.
  """
  def give_up_attempt(server, aid) do
    a = Store.read(server, &Map.fetch!(&1.attempts, aid))
    provider = Store.provider(server)

    with {:ok, %{"observation" => obs}} <-
           Provider.call(provider, :read_receiving_request, %{"url" => a.url, "attemptId" => aid}),
         {:ok, outcome} <- Store.transact(server, &Ledger.fail_attempt(&1, aid, obs)) do
      if outcome == :failed do
        case Provider.call(provider, :close_receiving_request, %{
               "url" => a.url,
               "attemptId" => aid
             }) do
          {:ok, %{"observation" => closed}} ->
            Store.transact(server, &Ledger.apply_observation(&1, closed))

          _ ->
            :ok
        end

        if a.authorisation_id do
          Store.transact(server, &Ledger.note_cancel_requested(&1, aid))

          Provider.call(provider, :cancel_authorisation, %{
            "authorisationId" => a.authorisation_id
          })
        end
      end

      {:ok, outcome}
    end
  end

  @doc """
  Pays an attempt as a payer of the harness would (payer-side operations, contract §6): authorise,
  continue, submit. Payer-side answers only ever permit `open → failed`; money is learned from the
  receiving side.
  """
  def pay_as(server, aid, payer_wallet) do
    provider = Store.provider(server)
    l = Store.ledger(server)
    a = Map.fetch!(l.attempts, aid)
    c = Map.fetch!(l.collections, a.collection_id)
    asset = %{code: c.asset.code, scale: c.asset.scale}
    # What the request still expects: never ask a payer for more (contract §6.1).
    received = (Map.get(l.receipts, a.url) || %{amount: 0}).amount

    with {:ok, %{"authorisationId" => auth}} <-
           Provider.call(provider, :authorise_payment, %{
             "attemptId" => aid,
             "payerWalletAddress" => payer_wallet,
             "receivingRequestUrl" => a.url,
             "receiveAmount" => Provider.amount(max(a.requested - received, 0), asset)
           }),
         :ok <- Store.transact(server, &Ledger.note_authorisation(&1, aid, auth)),
         {:ok, _} <- continue(server, provider, aid, auth),
         {:ok, %{"outgoingPayment" => op}} <-
           Provider.call(provider, :submit_payment, %{"authorisationId" => auth}) do
      {:ok, op}
    end
  end

  # A continuation error (`consent_denied`, `consent_lapsed`) carries no time; the adapter's
  # `payer.authorisationChanged` event, which does, records the same signal (`apply_events/1`).
  defp continue(_server, provider, _aid, auth),
    do: Provider.call(provider, :continue_authorisation, %{"authorisationId" => auth})

  @doc """
  Sends reminders to the obligations in `shown` (a list computed earlier, for display): each is
  re-checked after a reconciliation read, at the moment of sending (P20). Returns the ids sent to.
  """
  def send_reminders(server, shown, %Date{} = today, %DateTime{} = at) do
    Enum.filter(shown, fn oid ->
      eligible? =
        planted :p20_send_from_shown_list do
          true
        else
          for a <- Store.read(server, &Ledger.attempts_of(&1, oid)),
              a.url != nil,
              do: read_and_apply(server, a.url, a.id)

          Store.read(server, &Ledger.reminder_eligible?(&1, oid, today))
        end

      eligible? and Store.transact(server, &Ledger.record_reminder(&1, oid, today, at)) == :ok
    end)
  end

  @doc "Assigns a receipt held on a shared wallet to one of its collections, by hand (Q8)."
  def assign_receipt(server, url, cid, on),
    do: Store.transact(server, &Ledger.assign_receipt(&1, url, cid, on))

  @doc "Matches an unmatched receipt to an obligation by hand."
  def match_receipt(server, url, oid, leg, on),
    do: Store.transact(server, &Ledger.match_receipt(&1, url, oid, leg, on))

  defp random_id, do: :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)
end
