defmodule Orchestrator.Test.Replay do
  @moduledoc """
  Replays the fixtures through the orchestrator and the mock adapter: the simulated payers' reads
  (`simulation.reads`, cumulative levels, in `order`), the live payers as if they had paid
  `expectedReceived`, the unmatched receipts, and the scripted failure cases' steps.
  """

  import ExUnit.Assertions

  alias Orchestrator.Domain.{Ledger, Totals}
  alias Orchestrator.{Fixtures, Payments, Store}
  alias Orchestrator.Provider.Mock

  @start ~U[2026-12-10 09:00:00Z]

  def world(set, collection_ids, clock \\ @start) do
    wallets =
      for w <- Map.values(set.by["wallets"]), do: {w["address"], w["assetCode"], w["assetScale"]}

    {:ok, mock} = Mock.start_link(clock: clock, wallets: wallets, list: "all")
    ledger = Fixtures.seed(Ledger.new(), set, collection_ids)
    {:ok, store} = Store.start_link(provider: Mock.provider(mock), ledger: ledger)
    %{mock: mock, store: store}
  end

  def stop(w) do
    GenServer.stop(w.store)
    GenServer.stop(w.mock)
  end

  # --- simulated and live payers ----------------------------------------------------------------

  @doc "The events of a fixture file in order: live payers first (order 0), then reads and unmatched receipts."
  def events(doc) do
    obligations = Map.get(doc, "obligations", [])

    live = for o <- obligations, o["payer"]["mode"] == "live", do: {0, :live, o}

    reads =
      for o <- obligations,
          r <- get_in(o, ["simulation", "reads"]) || [],
          do: {r["order"], :read, {o, r}}

    unmatched = for u <- Map.get(doc, "unmatchedReceipts", []), do: {u["order"], :unmatched, u}
    Enum.sort_by(live ++ reads ++ unmatched, &elem(&1, 0))
  end

  def run_event(w, set, {_, :live, o}) do
    l = Store.ledger(w.store)
    ob = l.obligations[o["id"]]
    budget = String.to_integer(o["payer"]["expectedReceived"])

    Enum.reduce(Totals.legs(l, ob), budget, fn leg, budget ->
      l = Store.ledger(w.store)
      amount = min(budget, Totals.outstanding(l, l.obligations[o["id"]], leg))
      aid = "live-#{o["id"]}-#{leg || "all"}"
      {:ok, a} = start(w, o["id"], aid, leg)

      if amount > 0,
        do: :ok = Mock.pay(w.mock, a.url, amount),
        else: :ok = Mock.force_expire(w.mock, a.url)

      {:ok, _} = Payments.reconcile_attempt(w.store, aid)
      tick(w)
      budget - amount
    end)

    _ = set
    :ok
  end

  def run_event(w, _set, {_, :read, {o, r}}) do
    aid = r["attempt"]

    a =
      case Store.ledger(w.store).attempts[aid] do
        nil ->
          {:ok, a} = start(w, o["id"], aid, r["leg"])
          if r["requested"], do: assert(a.requested == String.to_integer(r["requested"]))
          a

        a ->
          a
      end

    observe(w, a, r["status"], String.to_integer(r["receivedAmount"]))
  end

  def run_event(w, set, {_, :unmatched, u}) do
    :ok =
      Mock.foreign_payment(
        w.mock,
        Fixtures.wallet_address(set, u["wallet"]),
        u["incomingPayment"],
        String.to_integer(u["receivedAmount"])
      )

    :ok = Payments.reconcile_collection(w.store, u["collection"])
  end

  defp start(w, oid, aid, leg) do
    now = Mock.now(w.mock)

    Payments.start_attempt(w.store, oid,
      attempt_id: aid,
      leg: leg,
      at: now,
      expires_at: DateTime.add(now, 86_400)
    )
  end

  @doc "Makes the mock's incoming payment show `status` and `level`, then reads it."
  def observe(w, a, status, level) do
    :ok = Mock.set_received(w.mock, a.url, level)

    case status do
      "expired" -> :ok = Mock.force_expire(w.mock, a.url)
      "completed" when level < a.requested -> :ok = Mock.close_by_owner(w.mock, a.url)
      _ -> :ok
    end

    {:ok, _} = Payments.reconcile_attempt(w.store, a.id)
    tick(w)
  end

  defp tick(w), do: Mock.advance(w.mock, 60)

  @doc "The attempt state a contract status leads to."
  def attempt_state("open"), do: :open
  def attempt_state("receiving"), do: :receiving
  def attempt_state("completed"), do: :complete
  def attempt_state(s) when s in ["expired", "not_found"], do: :expired

  # --- expectations -----------------------------------------------------------------------------

  def check_expectation(l, cid, e) do
    t = Totals.collection(l, cid)

    have = %{
      "received" => Integer.to_string(t.received),
      "owed" => Integer.to_string(t.owed),
      "outstanding" => Integer.to_string(t.outstanding),
      "excess" => Integer.to_string(t.excess),
      "progress" => Integer.to_string(t.progress),
      "pledged" => Integer.to_string(t.owed),
      "target" => if(t.target, do: Integer.to_string(t.target), else: ""),
      "targetReached" => t.target_reached,
      "collectionState" => Atom.to_string(t.state)
    }

    for {k, v} <- e["collection"] || %{},
        do:
          assert(have[k] == v, "#{e["id"]}: #{k} is #{inspect(have[k])}, expected #{inspect(v)}")

    os = Totals.obligations_of(l, cid)

    for {leg, want} <- e["legs"] || %{}, {k, v} <- want do
      f = %{"received" => &Totals.received/3, "owed" => &Totals.owed/3}[k]
      got = os |> Enum.map(&f.(l, &1, leg)) |> Enum.sum()
      assert Integer.to_string(got) == v, "#{e["id"]}: leg #{leg} #{k} is #{got}, expected #{v}"
    end

    if s = e["obligationStates"] do
      states = Enum.frequencies_by(os, &Totals.state(l, &1))
      assert Map.get(states, :paid, 0) == s["paid"]
      assert Map.get(states, :open, 0) == s["open"]
    end
  end

  # --- scripted cases ---------------------------------------------------------------------------

  def run_case(w, c) do
    Enum.with_index(c["steps"], 1)
    |> Enum.each(fn {step, i} ->
      {:ok, at, _} = DateTime.from_iso8601(step["at"])
      :ok = Mock.set_clock(w.mock, at)
      where = "#{c["id"]} step #{i}"

      refusal =
        case step["do"] do
          "createAttempt" ->
            {:ok, exp, _} = DateTime.from_iso8601(step["expiresAt"])

            res =
              Payments.start_attempt(w.store, c["obligation"],
                attempt_id: step["attempt"],
                by: step["by"],
                at: at,
                expires_at: exp
              )

            case res do
              {:ok, a} ->
                assert a.requested == String.to_integer(step["requested"]),
                       "#{where}: requested #{a.requested}"

                assert a.state == :open, "#{where}: attempt is #{a.state}"
                nil

              {:error, {:active_attempt, id, _}} ->
                %{"namesAttempt" => id}

              {:error, :collection_closed} ->
                %{"reason" => "collection closed"}
            end

          "observe" ->
            a = Store.ledger(w.store).attempts[step["attempt"]]
            observe(w, a, step["status"], String.to_integer(step["receivedAmount"]))
            nil

          "closeCollection" ->
            cid = Store.ledger(w.store).obligations[c["obligation"]].collection_id
            :ok = Store.transact(w.store, &Ledger.close_collection(&1, cid, at))
            nil
        end

      check_step(w, c["obligation"], step["expect"] || %{}, refusal, where)
    end)
  end

  defp check_step(w, oid, e, refusal, where) do
    if e["refused"],
      do: assert(refusal == e["refused"], "#{where}: refusal #{inspect(refusal)}"),
      else: assert(refusal == nil, "#{where}: refused #{inspect(refusal)}")

    l = Store.ledger(w.store)
    o = l.obligations[oid]

    for {aid, st} <- e["attempts"] || %{},
        do:
          assert(
            Atom.to_string(l.attempts[aid].state) == st,
            "#{where}: attempt #{aid} is #{l.attempts[aid].state}, expected #{st}"
          )

    for {k, f} <- [
          {"received", &Totals.received/2},
          {"applied", &Totals.applied/2},
          {"outstanding", &Totals.outstanding/2},
          {"excess", &Totals.excess/2}
        ],
        Map.has_key?(e, k),
        do:
          assert(
            Integer.to_string(f.(l, o)) == e[k],
            "#{where}: #{k} is #{f.(l, o)}, expected #{e[k]}"
          )

    if e["obligation"],
      do:
        assert(
          Atom.to_string(Totals.state(l, o)) == e["obligation"],
          "#{where}: obligation state"
        )
  end
end
