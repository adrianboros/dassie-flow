defmodule Orchestrator.Flow do
  @moduledoc """
  The acts the screens perform, each a short sequence of `Orchestrator.Payments` and adapter
  calls (`notes/money-rules.md` §4, adapter contract §6):

  1. `start_payment/2`: one attempt for an obligation (refused while another is active), the
     incoming payment at the collector's wallet, then the payer's authorisation, which answers
     with the wallet's interaction URL.
  2. `finish/1`: the wallet's callback. The adapter verifies the interaction hash and continues
     the grant; then the payment is submitted. Nothing here credits anything: money is learned
     from the receiving side, by `refresh/1` (reconciliation).

  What the payer's side said last about an attempt (the interaction URL, the callback's outcome,
  the outgoing payment) is kept per attempt in `Orchestrator.Flow.Sessions`, for the screens only.
  It is diagnostic and never an input to the totals.
  """

  alias Orchestrator.{Demo, Payments, Provider, Store}
  alias Orchestrator.Domain.{Ledger, PaymentAttempt, Totals}

  @attempt_seconds 24 * 3600

  defp store, do: Demo.store()
  defp now, do: DateTime.utc_now()

  # --- sessions (diagnostics for the screens) ----------------------------------------------------

  def sessions_child,
    do: %{
      id: __MODULE__.Sessions,
      start: {Agent, :start_link, [fn -> %{} end, [name: __MODULE__.Sessions]]}
    }

  def session(aid), do: Agent.get(__MODULE__.Sessions, &Map.get(&1, aid, %{}))

  defp put_session(aid, changes),
    do:
      Agent.update(
        __MODULE__.Sessions,
        &Map.update(&1, aid, Map.new(changes), fn s -> Map.merge(s, Map.new(changes)) end)
      )

  # --- acts ----------------------------------------------------------------------------------

  @doc """
  Starts an attempt for the obligation (for one leg of it, with `leg:`, in a split) and asks the payer's wallet for consent. Returns
  `{:ok, attempt_id}`, `{:error, {:active_attempt, attempt_id}}` or `{:error, reason}`.
  """
  def start_payment(oid, opts \\ []) do
    at = now()

    with {:ok, %PaymentAttempt{} = a} <-
           Payments.start_attempt(store(), oid,
             at: at,
             expires_at: DateTime.add(at, Keyword.get(opts, :seconds, @attempt_seconds)),
             by: Keyword.get(opts, :by, "guardian"),
             leg: Keyword.get(opts, :leg),
             today: Demo.today()
           ) do
      case a.state do
        :open ->
          put_session(a.id, payer: Keyword.get(opts, :payer))
          authorise(a.id)

        _ ->
          {:error, {:attempt, a.state, a.creation}}
      end
    else
      {:error, {:active_attempt, aid, _url}} -> {:error, {:active_attempt, aid}}
      {:error, _} = e -> e
    end
  end

  @doc """
  Asks the payer's wallet for consent for an open attempt: the first time, again after an error,
  and again for what is still due after a payment that failed, a consent that was refused or
  lapsed, or a callback that could not be used. Each time it asks for what the attempt's request
  still expects (requested less received), on the same request, under a new authorisation.
  """
  def authorise(aid, opts \\ []) do
    if payer = opts[:payer], do: put_session(aid, payer: payer)

    a = Store.read(store(), &Map.fetch!(&1.attempts, aid))
    l = Store.ledger(store())
    c = Map.fetch!(l.collections, a.collection_id)
    received = (Map.get(l.receipts, a.url) || %{amount: 0}).amount
    asset = %{code: c.asset.code, scale: c.asset.scale}

    input = %{
      "attemptId" => aid,
      "payerWalletAddress" => session(aid)[:payer] || Demo.payer_wallet(a.obligation_id),
      "receivingRequestUrl" => a.url,
      "receiveAmount" => Provider.amount(max(a.requested - received, 0), asset),
      "finishUri" => Demo.finish_uri()
    }

    case Provider.call(Store.provider(store()), :authorise_payment, input) do
      {:ok, %{"authorisationId" => auth} = out} ->
        :ok = Store.transact(store(), &Ledger.note_authorisation(&1, aid, auth))
        Orchestrator.NetworkView.note_quote(aid, input, out)

        # A new authorisation: what the payer's side said about an earlier one (its outgoing
        # payment) no longer describes this attempt's next payment.
        put_session(aid,
          stage: :awaiting_consent,
          interaction_url: out["interactionUrl"],
          consent_expires_at: out["consentExpiresAt"],
          quote: out["quote"],
          debit_limit: out["debitLimit"],
          outgoing: nil,
          error: nil
        )

        {:ok, aid}

      {:error, e} ->
        put_session(aid, stage: :authorise_failed, error: e)
        {:error, {:authorise, aid, e}}
    end
  end

  @doc """
  The wallet's callback: `params` carries `authorisation`, `hash` and `interact_ref` (the grant
  was approved) or neither (the browser came back without them). Returns `{:ok, attempt_id}` or
  `{:error, reason, attempt_id | nil}`.
  """
  def finish(%{"authorisation" => auth} = params) do
    case Store.read(store(), fn l ->
           Enum.find(Map.values(l.attempts), &(&1.authorisation_id == auth))
         end) do
      nil ->
        {:error, :unknown_authorisation, nil}

      %PaymentAttempt{id: aid} ->
        provider = Store.provider(store())

        input =
          %{"authorisationId" => auth}
          |> put_if("interactRef", params["interact_ref"])
          |> put_if("hash", params["hash"])

        result =
          case Provider.call(provider, :continue_authorisation, input) do
            {:ok, %{"status" => "approved"}} ->
              case Provider.call(provider, :submit_payment, %{"authorisationId" => auth}) do
                {:ok, %{"outgoingPayment" => op}} ->
                  put_session(aid, stage: :submitted, outgoing: op, error: nil)
                  {:ok, aid}

                {:error, e} ->
                  put_session(aid, stage: :submit_failed, error: e)
                  {:error, {:submit, e}, aid}
              end

            {:ok, %{"status" => "pending"}} ->
              put_session(aid, stage: :awaiting_consent, error: nil)
              {:error, :pending, aid}

            {:error, e} ->
              put_session(aid, stage: :continue_failed, error: e)
              {:error, {:continue, e}, aid}
          end

        Payments.apply_events(store())
        result
    end
  end

  def finish(_), do: {:error, :no_authorisation, nil}

  defp put_if(map, _k, nil), do: map
  defp put_if(map, k, v), do: Map.put(map, k, v)

  @doc "Reads every incoming payment of the obligation's attempts and applies what it shows."
  def refresh(oid) do
    for a <- Store.read(store(), &Ledger.attempts_of(&1, oid)) do
      cond do
        a.url != nil ->
          Payments.reconcile_attempt(store(), a.id)

        a.state == :created and a.creation == :unknown ->
          Payments.resolve_lost_creation(store(), a.id)

        true ->
          :ok
      end
    end

    Payments.apply_events(store())
    :ok
  end

  @doc "Reconciles a collection: its attempts' reads and the collector wallets' lists."
  def reconcile(cid) do
    Payments.reconcile_collection(store(), cid)
    Payments.apply_events(store())
  end

  @doc "Reads the payer's outgoing payment of an attempt, for diagnostics."
  def read_outgoing(aid) do
    with %{outgoing: %{"url" => url}} <- session(aid),
         a = Store.read(store(), &Map.fetch!(&1.attempts, aid)),
         auth when is_binary(auth) <- a.authorisation_id,
         {:ok, %{"outgoingPayment" => op}} <-
           Provider.call(Store.provider(store()), :read_payment, %{
             "url" => url,
             "authorisationId" => auth
           }) do
      put_session(aid, outgoing: op)
      Payments.apply_events(store())
    end

    :ok
  end

  @doc "Sends the reminders of `shown` (re-checked at the moment of sending, P20)."
  def send_reminders(shown), do: Payments.send_reminders(store(), shown, Demo.today(), now())

  # --- reads for the screens -----------------------------------------------------------------

  def ledger, do: Store.ledger(store())

  def obligation_attempts(l, oid),
    do: l |> Ledger.attempts_of(oid) |> Enum.sort_by(& &1.created_at, {:desc, DateTime})

  def active_attempt(l, oid, leg \\ nil), do: Ledger.active_attempt(l, oid, leg)

  def collection_totals(l, cid), do: Totals.collection(l, cid)
end
