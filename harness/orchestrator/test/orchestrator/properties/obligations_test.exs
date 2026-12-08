defmodule Orchestrator.Properties.ObligationsTest do
  @moduledoc "P10, P13, P16, P17, P18, P20 of notes/money-rules.md §6, each with its planted fault."
  use ExUnit.Case, async: false
  use ExUnitProperties

  import Orchestrator.Test.Model
  alias Orchestrator.Domain.{Ledger, Totals}
  alias Orchestrator.{Payments, Store}
  alias Orchestrator.Provider.Mock

  defp parts_gen(min \\ 2) do
    gen all(
          weights <- list_of(integer(1..5), min_length: min, max_length: 6),
          gaps <- list_of(integer(1..30), length: length(weights))
        ) do
      {parts, _} =
        Enum.zip(weights, gaps)
        |> Enum.map_reduce(~D[2026-12-17], fn {wt, g}, d ->
          d = Date.add(d, g)
          {%{weight: wt, due: d}, d}
        end)

      parts
    end
  end

  # --- P10 --------------------------------------------------------------------------------------

  defp p10 do
    check all(parts <- parts_gen(), total <- integer(1..100_000), accept <- integer(0..6)) do
      accepted_on = Date.add(~D[2026-12-10], accept)

      issued = fn signup ->
        l =
          ledger([{"o1", [total]}],
            options: [%{id: "inst", parts: parts}],
            option: "inst",
            signup: signup,
            accepted_on: accepted_on
          )

        l.obligations["o1"].schedule
      end

      on = issued.(true)
      off = issued.(false)
      n = length(parts)

      assert length(on) == n and length(off) == n
      assert Enum.sum(Enum.map(on, & &1.amount)) == total
      assert Enum.sum(Enum.map(off, & &1.amount)) == total
      assert hd(on).due == accepted_on
      assert hd(off).due == hd(parts).due
      # Toggling the setting changes due dates, never the amounts.
      assert Enum.map(on, & &1.amount) == Enum.map(off, & &1.amount)
      assert tl(on) == tl(off)
    end
  end

  property "P10: instalments sum to owed; the signup setting moves the first due date only" do
    p10()
  end

  test "P10 planted fault (prepend a signup instalment) is caught" do
    assert_fault_caught(:p10_prepend_signup_instalment, &p10/0)
  end

  # Owner decision (8 Dec), Q9: a waiver or a downward adjustment comes off the latest scheduled
  # amounts first, so the schedule keeps summing to owed and what is already due stays due. Owner
  # decision (8 Dec): an upward adjustment adds to the latest scheduled amount. It is recorded
  # before the waivers here, so that they may take off more than the schedule issued.
  defp p10_waivers do
    check all(
            parts <- parts_gen(),
            total <- integer(10..10_000),
            raise <- integer(0..2000),
            cuts <- list_of(integer(1..4000), min_length: 1, max_length: 3),
            lower <- integer(0..2000),
            signup <- boolean()
          ) do
      l =
        ledger([{"o1", [total]}],
          options: [%{id: "inst", parts: parts}],
          option: "inst",
          signup: signup
        )

      l =
        if raise > 0,
          do: ok!(Ledger.add_adjustment(l, "o1", %{id: "j0", amount: raise, on: d0()})),
          else: l

      l =
        cuts
        |> Enum.with_index()
        |> Enum.reduce(l, fn {c, i}, l ->
          owed = Totals.owed(l, l.obligations["o1"])

          if owed > 0,
            do: ok!(Ledger.add_waiver(l, "o1", %{id: "w#{i}", amount: min(c, owed), on: d0()})),
            else: l
        end)

      owed = Totals.owed(l, l.obligations["o1"])
      l = ok!(Ledger.add_adjustment(l, "o1", %{id: "j1", amount: -min(lower, owed), on: d0()}))
      o = l.obligations["o1"]
      issued = Enum.sort_by(o.schedule, & &1.due, Date)
      # The upward adjustment goes on the latest scheduled amount.
      issued = List.update_at(issued, -1, &%{&1 | amount: &1.amount + raise})
      now = l |> Totals.schedule(o) |> Enum.sort_by(& &1.due, Date)

      assert Enum.map(now, & &1.due) == Enum.map(issued, & &1.due)
      assert Enum.sum(Enum.map(now, & &1.amount)) == Totals.owed(l, o)

      # Oracle: each amount loses what the reduction leaves after every later amount took its all.
      reduction = Enum.sum(Enum.map(issued, & &1.amount)) - Totals.owed(l, o)

      for {item, k} <- Enum.with_index(issued) do
        later = issued |> Enum.drop(k + 1) |> Enum.map(& &1.amount) |> Enum.sum()
        taken = min(item.amount, max(reduction - later, 0))
        assert Enum.at(now, k).amount == item.amount - taken
      end

      tally(if reduction > List.last(issued).amount, do: :spans, else: :last_only)
      if raise > 0 and reduction < List.last(issued).amount, do: tally(:raised)
    end
  end

  property "P10 (Q9): waivers and downward adjustments come off the latest scheduled amounts first; an upward adjustment adds to the latest" do
    assert_reached([:spans, :last_only, :raised], &p10_waivers/0)
  end

  test "P10 planted fault (an upward adjustment added to the earliest scheduled amount) is caught" do
    assert_fault_caught(:p10_raise_earliest, &p10_waivers/0)
  end

  test "P10 (Q9) planted fault (a waiver reduces the earliest scheduled amounts) is caught" do
    assert_fault_caught(:p10_waiver_reduces_earliest, &p10_waivers/0)
  end

  # --- P13 --------------------------------------------------------------------------------------

  defp p13 do
    check all(
            owed <- integer(1..100),
            # nothing received in about half the cases, so "waived to zero, unpaid" is reached
            paid <- one_of([constant(0), integer(0..100)]),
            waive_all? <- boolean(),
            waiver <- integer(1..owed)
          ) do
      waiver = if waive_all?, do: owed, else: waiver

      l =
        ledger([{"o1", [owed]}])
        |> create("o1", "a1")
        |> read("a1", min(paid, owed), expired: true)

      o = l.obligations["o1"]
      before = %{owed: Totals.owed(l, o), received: Totals.received(l, o)}
      check_paid_iff(l, o)

      # A waiver beyond owed is refused and changes nothing (owner decision, 8 Dec, Q6).
      assert {:error, :owed_below_zero} =
               Ledger.add_waiver(l, "o1", %{id: "w0", amount: owed + 1, on: d0()})

      lw = l |> Ledger.add_waiver("o1", %{id: "w1", amount: waiver, on: d0()}) |> ok!()
      ow = lw.obligations["o1"]
      assert Totals.owed(lw, ow) == before.owed - waiver
      assert Totals.owed(lw, ow) >= 0
      assert Totals.received(lw, ow) == before.received
      check_paid_iff(lw, ow)

      cond do
        Totals.owed(lw, ow) == 0 and before.received == 0 -> tally(:waived_to_zero_unpaid)
        Totals.state(lw, ow) == :paid -> tally(:paid_after_waiver)
        true -> tally(:open_after_waiver)
      end

      lu = lw |> Ledger.withdraw_waiver("o1", "w1", Date.add(d0(), 1)) |> ok!()
      ou = lu.obligations["o1"]
      assert Totals.owed(lu, ou) == before.owed
      assert Totals.received(lu, ou) == before.received
      check_paid_iff(lu, ou)
    end
  end

  defp check_paid_iff(l, o) do
    paid? = Totals.outstanding(l, o) == 0
    assert Totals.state(l, o) == if(paid?, do: :paid, else: :open)
  end

  property "P13: paid iff outstanding = 0, owed never negative, waived to zero is paid; a waiver never adds to received" do
    assert_reached([:waived_to_zero_unpaid, :paid_after_waiver, :open_after_waiver], &p13/0)
  end

  test "P13 planted fault (paid only when owed > 0, so a waived-to-zero obligation stays open) is caught" do
    assert_fault_caught(:p13_paid_needs_owed, &p13/0)
  end

  test "P13 alternative planted fault (record a waiver as a receipt) is caught" do
    assert_fault_caught(:p13_waiver_as_receipt, &p13/0)
  end

  # --- P16 --------------------------------------------------------------------------------------

  defp p16 do
    check all(
            owed <- integer(10..100),
            steps <- list_of(integer(1..20), min_length: 2, max_length: 5)
          ) do
      l = ledger([{"o1", [owed]}]) |> create("o1", "a1")

      Enum.scan(steps, &(&1 + &2))
      |> Enum.reduce(l, fn level, l ->
        l = read(l, "a1", level)

        views =
          Enum.map([:guardian_a, :guardian_b, :organiser, :collector], &Totals.view(l, "o1", &1))

        assert Enum.uniq(views) |> length() == 1
        assert hd(views).applied == min(level, owed)
        assert hd(views).outstanding == owed - min(level, owed)
        l
      end)
    end
  end

  property "P16: every viewer sees totals recomputed at read time, and sees a new receipt" do
    p16()
  end

  test "P16 planted fault (cache applied at the first receipt) is caught" do
    assert_fault_caught(:p16_cache_applied, &p16/0)
  end

  # --- P17 --------------------------------------------------------------------------------------

  defp p17 do
    check all(
            draft_lines <- list_of(integer(1..50), min_length: 1, max_length: 3),
            issued_lines <- list_of(integer(1..50), min_length: 1, max_length: 3),
            edit <- list_of(integer(1..50), min_length: 1, max_length: 3),
            waivers <- list_of(integer(1..5), max_length: 2),
            adjustments <- list_of(integer(-5..20), max_length: 2)
          ) do
      l = ledger([], cid: "c1")
      o = obligation("o1", "c1", draft_lines)
      l = l |> Ledger.put_obligation(o) |> ok!()

      # Draft lines can change.
      new_lines = obligation("o1", "c1", issued_lines).lines
      l = l |> Ledger.edit_lines("o1", new_lines) |> ok!()
      l = l |> Ledger.issue("o1", d0()) |> ok!()
      at_issue = Enum.sum(issued_lines)

      # After issue a change is refused; only waivers and adjustments, each a record of its own.
      assert {:error, :obligation_issued} =
               Ledger.edit_lines(l, "o1", obligation("o1", "c1", edit).lines)

      l =
        with {:ok, l} <- Ledger.edit_lines(l, "o1", obligation("o1", "c1", edit).lines),
             do: l,
             else: (_ -> l)

      l =
        waivers
        |> Enum.with_index()
        |> Enum.reduce(l, fn {w, i}, l ->
          case Ledger.add_waiver(l, "o1", %{id: "w#{i}", amount: w, on: d0()}) do
            {:ok, l} -> l
            {:error, _} -> l
          end
        end)

      l =
        adjustments
        |> Enum.with_index()
        |> Enum.reduce(l, fn {a, i}, l ->
          case Ledger.add_adjustment(l, "o1", %{id: "adj#{i}", amount: a, on: d0()}) do
            {:ok, l} -> l
            {:error, _} -> l
          end
        end)

      o = l.obligations["o1"]
      waived = o.waivers |> Enum.map(& &1.amount) |> Enum.sum()
      adjusted = o.adjustments |> Enum.map(& &1.amount) |> Enum.sum()
      assert Totals.owed(l, o) == at_issue - waived + adjusted
    end
  end

  property "P17: lines change only in draft; after issue owed = lines at issue − waivers + adjustments" do
    p17()
  end

  test "P17 planted fault (edit lines after issue without a record) is caught" do
    assert_fault_caught(:p17_edit_after_issue, &p17/0)
  end

  # --- P18 --------------------------------------------------------------------------------------

  defp p18 do
    check all(parts <- parts_gen(), total <- integer(10..1000), frac <- integer(0..100)) do
      l = ledger([{"o1", [total]}], options: [%{id: "inst", parts: parts}], option: "inst")
      paid = div(total * frac, 100)
      l = if paid > 0, do: l |> create("o1", "a1") |> read("a1", paid), else: l
      o = l.obligations["o1"]
      applied = Totals.applied(l, o)
      filled = Totals.schedule_fill(l, o)

      ordered = Enum.sort_by(o.schedule, & &1.due, Date)

      for k <- 1..length(ordered) do
        prefix = Enum.take(ordered, k) |> Enum.map(& &1.amount) |> Enum.sum()
        got = Enum.take(filled, k) |> Enum.map(& &1.filled) |> Enum.sum()
        assert got == min(applied, prefix)
      end
    end
  end

  property "P18: applied money fills scheduled amounts oldest due date first" do
    p18()
  end

  test "P18 planted fault (fill newest first) is caught" do
    assert_fault_caught(:p18_fill_newest_first, &p18/0)
  end

  # --- P20 --------------------------------------------------------------------------------------

  # After the list is shown, each obligation's situation may change before sending:
  # :none, :attempt (an attempt starts), :paid_unread (an attempt is paid at the provider, not yet
  # reconciled), :close (the collection closes).
  defp p20 do
    check all(
            changes <-
              list_of(member_of([:none, :attempt, :paid_unread]), min_length: 1, max_length: 4),
            close? <- boolean(),
            max_runs: 40
          ) do
      today = ~D[2026-12-20]
      at = ~U[2026-12-20 09:00:00Z]
      obligations = changes |> Enum.with_index(1) |> Enum.map(fn {_, i} -> {"o#{i}", [25]} end)
      w = world(ledger: ledger(obligations), clock: at)

      shown = Store.read(w.store, &Ledger.reminder_list(&1, "c1", today))
      assert length(shown) == length(changes)

      for {change, i} <- Enum.with_index(changes, 1), change != :none do
        {:ok, a} =
          Payments.start_attempt(w.store, "o#{i}",
            attempt_id: "a#{i}",
            at: at,
            expires_at: DateTime.add(at, 3600)
          )

        if change == :paid_unread do
          # Paid at the provider and not yet reconciled: the read at sending finds it paid.
          :ok = Mock.pay(w.mock, a.url, 25)
        end
      end

      if close?, do: :ok = Store.transact(w.store, &Ledger.close_collection(&1, "c1", at))

      sent = Payments.send_reminders(w.store, shown, today, at)
      l = Store.ledger(w.store)
      stop(w)

      for oid <- sent do
        assert Ledger.reminder_eligible?(l, oid, today),
               "reminder sent to #{oid}, which is not eligible"
      end

      assert Enum.sort(sent) ==
               Enum.sort(Enum.filter(shown, &Ledger.reminder_eligible?(l, &1, today)))
    end
  end

  property "P20: a reminder goes only to an eligible obligation, rechecked at the moment of sending" do
    p20()
  end

  test "P20 planted fault (send from the list computed when shown) is caught" do
    assert_fault_caught(:p20_send_from_shown_list, &p20/0)
  end

  test "P20: eligibility is rechecked after a reconciliation read at sending" do
    today = ~D[2026-12-20]
    at = ~U[2026-12-20 09:00:00Z]
    w = world(ledger: ledger([{"o1", [25]}]), clock: at)

    {:ok, a} =
      Payments.start_attempt(w.store, "o1",
        attempt_id: "a1",
        at: at,
        expires_at: DateTime.add(at, 3600)
      )

    # The request expires at the provider; until a read, the store still sees it active.
    :ok = Mock.force_expire(w.mock, a.url)
    refute Store.read(w.store, &Ledger.reminder_eligible?(&1, "o1", today))
    assert ["o1"] = Payments.send_reminders(w.store, ["o1"], today, at)
    stop(w)
  end
end
