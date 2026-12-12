defmodule Orchestrator.Properties.AttemptsTest do
  @moduledoc "P4, P5, P8, P15, P22 of notes/money-rules.md §6, each with its planted fault."
  use ExUnit.Case, async: false
  use ExUnitProperties

  import Orchestrator.Test.Model
  alias Orchestrator.Domain.{Ledger, PaymentAttempt, Totals}
  alias Orchestrator.{Payments, Store}
  alias Orchestrator.Provider.Mock

  # --- P4 ---------------------------------------------------------------------------------------

  defp p4 do
    check all(n <- integer(2..6), max_runs: 30) do
      w = world(ledger: ledger([{"o1", [25]}]))

      results =
        1..n
        |> Enum.map(fn i ->
          Task.async(fn ->
            Payments.start_attempt(w.store, "o1",
              attempt_id: "a#{i}",
              by: "guardian-#{i}",
              at: t0(),
              expires_at: DateTime.add(t0(), 3600)
            )
          end)
        end)
        |> Task.await_many()

      l = Store.ledger(w.store)
      stop(w)

      active = l.attempts |> Map.values() |> Enum.filter(&PaymentAttempt.active?/1)
      assert [%{id: winner}] = active
      assert [{:ok, %{id: ^winner}}] = Enum.filter(results, &match?({:ok, _}, &1))
      refusals = Enum.reject(results, &match?({:ok, _}, &1))
      assert length(refusals) == n - 1
      assert Enum.all?(refusals, &match?({:error, {:active_attempt, ^winner, _}}, &1))
    end
  end

  property "P4: N guardians creating at once yield exactly one attempt and N − 1 refusals naming it" do
    p4()
  end

  test "P4 planted fault (check and insert as two store steps) is caught" do
    assert_fault_caught(:p4_check_then_insert, &p4/0)
  end

  # --- P5 ---------------------------------------------------------------------------------------

  defp p5 do
    check all(rounds <- list_of(integer(0..9), min_length: 1, max_length: 4), max_runs: 40) do
      w = world(ledger: ledger([{"o1", [100]}]))

      Enum.with_index(rounds, 1)
      |> Enum.each(fn {paid, i} ->
        assert {:ok, a} =
                 Payments.start_attempt(w.store, "o1",
                   attempt_id: "a#{i}",
                   at: t0(),
                   expires_at: DateTime.add(t0(), 3600)
                 )

        # A second guardian while it is active: refused, and nothing is created for the refusal.
        aid = a.id

        assert {:error, {:active_attempt, ^aid, _}} =
                 Payments.start_attempt(w.store, "o1",
                   attempt_id: "b#{i}",
                   at: t0(),
                   expires_at: DateTime.add(t0(), 3600)
                 )

        if paid > 0, do: :ok = Mock.pay(w.mock, a.url, paid)
        :ok = Mock.force_expire(w.mock, a.url)
        assert {:ok, _} = Payments.reconcile_attempt(w.store, a.id)
        # A second read of the expired request: it never leaves expired.
        assert {:ok, _} = Payments.reconcile_attempt(w.store, a.id)
        assert Store.ledger(w.store).attempts[aid].state == :expired
      end)

      l = Store.ledger(w.store)
      created = Mock.created_urls(w.mock)
      stop(w)

      assert length(created) == length(rounds)

      for u <- created do
        assert [%{state: :expired}] = l.attempts |> Map.values() |> Enum.filter(&(&1.url == u))
      end

      assert Totals.received(l, l.obligations["o1"]) == Enum.sum(rounds)
    end
  end

  property "P5: expired attempts stay expired, a new one can follow, nothing is orphaned" do
    p5()
  end

  test "P5 planted fault (delete the attempt row on expiry) is caught" do
    assert_fault_caught(:p5_delete_on_expiry, &p5/0)
  end

  test "P5 alternative planted fault (create the incoming payment before the attempt row) is caught" do
    assert_fault_caught(:p5_create_before_row, &p5/0)
  end

  # --- P8 ---------------------------------------------------------------------------------------

  defp p8 do
    check all(days_late <- integer(-5..20), received <- integer(1..20), later <- integer(1..5)) do
      today = Date.add(~D[2026-12-16], days_late)
      at = DateTime.new!(today, ~T[09:00:00], "Etc/UTC")

      # The same obligation, due on 16 Dec, before or after its due date: creation is the same.
      l = ledger([{"o1", [25]}])
      if days_late >= 0, do: tally(:due), else: tally(:not_yet_due)

      assert {:ok, _, %{requested: 25}} =
               Ledger.reserve_attempt(l, "o1", nil, %{
                 id: "a1",
                 at: at,
                 today: today,
                 expires_at: DateTime.add(at, 3600)
               })

      {l, a} = create_a(l, "o1", "a1", at: at, today: today)
      assert a.requested == 25

      l = read(l, "a1", received, at: at)
      l = l |> Ledger.close_collection("c1", at) |> ok!()

      assert {:error, :collection_closed} =
               Ledger.reserve_attempt(l, "o1", nil, %{
                 id: "a2",
                 at: at,
                 expires_at: DateTime.add(at, 60)
               })

      l2 = read(l, "a1", received + later, at: DateTime.add(at, 60))
      assert l2.receipts[a.url].amount == received + later
      assert Totals.received(l2, l2.obligations["o1"]) == received + later
    end
  end

  property "P8: a due date blocks nothing; after close, creation is refused but receipts still count" do
    assert_reached([:due, :not_yet_due], &p8/0)
  end

  # After close, reconciliation goes on through the adapter: a payment made after close is found
  # by reconcile_collection and counted.
  defp p8_reconcile_after_close do
    check all(received <- integer(1..20), later <- integer(1..5), max_runs: 25) do
      w = world(ledger: ledger([{"o1", [25]}]))

      {:ok, a} =
        Payments.start_attempt(w.store, "o1",
          attempt_id: "a1",
          at: t0(),
          expires_at: DateTime.add(t0(), 3600)
        )

      :ok = Mock.pay(w.mock, a.url, received)
      :ok = Payments.reconcile_collection(w.store, "c1")
      :ok = Store.transact(w.store, &Ledger.close_collection(&1, "c1", t0()))
      :ok = Mock.pay(w.mock, a.url, later)
      :ok = Payments.reconcile_collection(w.store, "c1")
      l = Store.ledger(w.store)
      stop(w)

      assert Totals.received(l, l.obligations["o1"]) == received + later
    end
  end

  property "P8: a closed collection is still reconciled through the adapter" do
    p8_reconcile_after_close()
  end

  test "P8 alternative planted fault (stop reconciling closed collections) is caught" do
    assert_fault_caught(:p8_stop_reconciling_closed, &p8_reconcile_after_close/0)
  end

  test "P8 planted fault (refuse creation when due now > 0) is caught" do
    assert_fault_caught(:p8_refuse_when_overdue, &p8/0)
  end

  # --- P15 --------------------------------------------------------------------------------------

  defp p15 do
    check all(
            owed <- integer(10..100),
            partials <- list_of(integer(1..9), min_length: 1, max_length: 4)
          ) do
      l = ledger([{"o1", [owed]}])

      {l, _} =
        partials
        |> Enum.with_index(1)
        |> Enum.reduce({l, owed}, fn {p, i}, {l, _} ->
          o = l.obligations["o1"]
          outstanding = Totals.outstanding(l, o)

          if outstanding > 0 do
            {l, a} = create_a(l, "o1", "a#{i}")
            assert a.requested == outstanding
            assert a.requested <= outstanding
            {read(l, "a#{i}", min(p, outstanding - 1), expired: true), outstanding}
          else
            {l, outstanding}
          end
        end)

      # The replacement after the partials asks for exactly the remainder.
      o = l.obligations["o1"]
      remainder = Totals.outstanding(l, o)
      assert remainder == owed - Totals.applied(l, o)
      {_, a} = create_a(l, "o1", "last")
      assert a.requested == remainder
    end
  end

  defp p15_due_now do
    check all(
            weights <- list_of(integer(1..3), min_length: 2, max_length: 4),
            total <- integer(10..90)
          ) do
      parts =
        weights
        |> Enum.with_index()
        |> Enum.map(fn {wt, i} -> %{weight: wt, due: Date.add(~D[2026-12-11], 7 * i)} end)

      l = ledger([{"o1", [total]}], options: [%{id: "inst", parts: parts}], option: "inst")
      today = ~D[2026-12-12]
      o = l.obligations["o1"]
      due = Totals.due_now(l, o, today)

      {_, a} =
        create_a(l, "o1", "a1", amount: :due_now, today: today, at: ~U[2026-12-12 09:00:00Z])

      assert a.requested == min(due, Totals.outstanding(l, o))
    end
  end

  property "P15: requested is outstanding at creation; a replacement after a partial asks for the remainder" do
    p15()
  end

  property "P15: a payer may choose to pay only what is due now" do
    p15_due_now()
  end

  test "P15 planted fault (request owed on every attempt) is caught" do
    assert_fault_caught(:p15_request_owed, &p15/0)
  end

  # --- P22 --------------------------------------------------------------------------------------

  defp lost(l) do
    {:ok, l, _} =
      Ledger.reserve_attempt(l, "o1", nil, %{
        id: "a1",
        at: t0(),
        expires_at: DateTime.add(t0(), 3600)
      })

    l
    |> Ledger.record_creation_result(
      "a1",
      {:error, %{"code" => "transport", "outcome" => "unknown"}}
    )
    |> ok!()
  end

  # Offsets from the requested expiry: before it, inside the seven-day window, after it, and the
  # exact boundaries, each region about equally often.
  defp offset_gen do
    one_of([
      integer(-86_400..0),
      integer(1..(7 * 86_400 - 1)),
      integer((7 * 86_400)..(9 * 86_400)),
      member_of([-1, 0, 1, 7 * 86_400 - 1, 7 * 86_400, 7 * 86_400 + 1])
    ])
  end

  defp p22 do
    check all(offset <- offset_gen(), shown? <- boolean()) do
      l = lost(ledger([{"o1", [25]}]))
      expires = l.attempts["a1"].expires_at
      taken = DateTime.add(expires, offset)

      items =
        if shown?,
          do: [
            obs(url(w_school(), "a1"), :open, 0, attempt_id: "a1", incoming: 25, source: "list")
          ],
          else: []

      l = l |> Ledger.resolve_lost_creation("a1", items, taken) |> ok!()
      a = l.attempts["a1"]
      in_window? = offset > 0 and offset < 7 * 86_400

      cond do
        shown? ->
          tally(:shown)
          assert a.state == :open and a.url == url(w_school(), "a1")

        in_window? ->
          tally(:in_window)
          assert a.state == :failed

        true ->
          tally(if offset <= 0, do: :before_expiry, else: :after_retention)
          assert a.state == :created
      end

      if a.state == :created do
        assert {:error, {:active_attempt, "a1", nil}} =
                 Ledger.reserve_attempt(l, "o1", nil, %{
                   id: "a2",
                   at: taken,
                   expires_at: DateTime.add(taken, 60)
                 })
      end
    end
  end

  property "P22: an unknown creation fails only on an empty list taken within seven days after its expiry" do
    assert_reached([:shown, :in_window, :before_expiry, :after_retention], &p22/0)
  end

  property "P22: without the provider's time an empty list resolves nothing" do
    check all(offset <- integer(-3600..(9 * 86_400))) do
      l = lost(ledger([{"o1", [25]}]))
      l = l |> Ledger.resolve_lost_creation("a1", [], nil) |> ok!()
      assert l.attempts["a1"].state == :created
      _ = offset
    end
  end

  test "P22 planted fault (any empty list proves non-creation) is caught" do
    assert_fault_caught(:p22_any_empty_list_fails, &p22/0)
  end

  test "P22 through the mock: a lost creation found by its identifier, and one never made" do
    w = world(ledger: ledger([{"o1", [25]}, {"o2", [25]}]))
    :ok = Mock.script_create(w.mock, {:lost, "transport"})
    exp = DateTime.add(t0(), 3600)

    assert {:ok, %{state: :created, creation: :unknown}} =
             Payments.start_attempt(w.store, "o1", attempt_id: "a1", at: t0(), expires_at: exp)

    assert :ok = Payments.resolve_lost_creation(w.store, "a1")

    assert %{state: :open, url: "https://d6.localhost:26006/incoming-payments/a1"} =
             Store.ledger(w.store).attempts["a1"]

    :ok = Mock.script_create(w.mock, {:unknown, "unavailable"})

    assert {:ok, %{state: :created}} =
             Payments.start_attempt(w.store, "o2", attempt_id: "b1", at: t0(), expires_at: exp)

    assert :ok = Payments.resolve_lost_creation(w.store, "b1")
    assert Store.ledger(w.store).attempts["b1"].state == :created
    :ok = Mock.advance(w.mock, 7200)
    assert :ok = Payments.resolve_lost_creation(w.store, "b1")
    assert Store.ledger(w.store).attempts["b1"].state == :failed
    stop(w)
  end

  test "P22 through reconciliation: reconciling the collection resolves a lost creation" do
    w = world(ledger: ledger([{"o1", [25]}, {"o2", [25]}]))
    exp = DateTime.add(t0(), 3600)
    :ok = Mock.script_create(w.mock, {:lost, "transport"})

    {:ok, %{state: :created}} =
      Payments.start_attempt(w.store, "o1", attempt_id: "a1", at: t0(), expires_at: exp)

    :ok = Mock.script_create(w.mock, {:unknown, "unavailable"})

    {:ok, %{state: :created}} =
      Payments.start_attempt(w.store, "o2", attempt_id: "b1", at: t0(), expires_at: exp)

    :ok = Payments.reconcile_collection(w.store, "c1")
    l = Store.ledger(w.store)

    assert %{state: :open, url: "https://d6.localhost:26006/incoming-payments/a1"} =
             l.attempts["a1"]

    assert l.attempts["b1"].state == :created

    :ok = Mock.advance(w.mock, 7200)
    :ok = Payments.reconcile_collection(w.store, "c1")
    assert Store.ledger(w.store).attempts["b1"].state == :failed
    stop(w)
  end

  test "P22 through the mock: a provider that gives no time never fails a lost creation" do
    w = world(ledger: ledger([{"o1", [25]}]), provider_time: false)
    :ok = Mock.script_create(w.mock, {:unknown, "unavailable"})
    exp = DateTime.add(t0(), 3600)

    assert {:ok, %{state: :created}} =
             Payments.start_attempt(w.store, "o1", attempt_id: "b1", at: t0(), expires_at: exp)

    :ok = Mock.advance(w.mock, 7200)
    assert :ok = Payments.resolve_lost_creation(w.store, "b1")
    assert Store.ledger(w.store).attempts["b1"].state == :created
    stop(w)
  end
end
