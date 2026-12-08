defmodule Orchestrator.Properties.ReconciliationTest do
  @moduledoc "P1, P2, P3, P6, P7, P19, P21 of notes/money-rules.md §6, each with its planted fault."
  use ExUnit.Case, async: false
  use ExUnitProperties

  import Orchestrator.Test.Model
  alias Orchestrator.Domain.{Ledger, Totals}
  alias Orchestrator.{Payments, Store}

  # A non-decreasing list of cumulative levels, each read 1–3 times.
  defp levels(max) do
    gen all(
          xs <- list_of(integer(0..max), min_length: 1, max_length: 8),
          reps <- list_of(integer(1..3), length: length(xs))
        ) do
      xs |> Enum.sort() |> Enum.zip(reps) |> Enum.flat_map(fn {x, n} -> List.duplicate(x, n) end)
    end
  end

  # --- P1 ---------------------------------------------------------------------------------------

  defp p1 do
    check all(owed <- integer(1..100), reads <- levels(120), order <- constant(:shuffle)) do
      l = ledger([{"o1", [owed]}]) |> create("o1", "a1")

      l =
        Enum.reduce(reads, l, fn r, l ->
          l = read(l, "a1", r)
          o = l.obligations["o1"]
          assert Totals.received(l, o) == Enum.max([0 | Enum.take_while(reads, &(&1 <= r))])
          l
        end)

      received = Totals.received(l, l.obligations["o1"])
      assert received == Enum.max(reads)
      tally(if received > owed, do: :beyond_owed, else: :within_owed)
      if length(reads) > length(Enum.uniq(reads)), do: tally(:repeated_read)

      # Reading the same payment again any number of times, in any order, changes nothing.
      _ = order
      again = Enum.reduce(Enum.shuffle(reads), l, &read(&2, "a1", &1))
      assert Totals.received(again, again.obligations["o1"]) == received
    end
  end

  property "P1: received(O) is the sum of the latest amount read per distinct incoming payment" do
    assert_reached([:beyond_owed, :within_owed, :repeated_read], &p1/0)
  end

  test "P1 planted fault (add the value read instead of setting it) is caught" do
    assert_fault_caught(:p1_add_instead_of_set, &p1/0)
  end

  # --- P2 ---------------------------------------------------------------------------------------

  defp reads_for_two do
    gen all(r1 <- levels(60), r2 <- levels(60)) do
      Enum.map(r1, &{"a1", &1}) ++ Enum.map(r2, &{"a2", &1})
    end
  end

  defp apply_reads(l, reads) do
    Enum.reduce(reads |> Enum.with_index(), l, fn {{aid, r}, i}, l ->
      read(l, aid, r, at: DateTime.add(t0(), i))
    end)
  end

  defp summary(l) do
    receipts = l.receipts |> Map.values() |> Enum.map(&{&1.url, &1.amount}) |> Enum.sort()
    {receipts, Totals.collection(l, "c1")}
  end

  defp p2 do
    check all(reads <- reads_for_two(), shuffled <- constant(nil)) do
      _ = shuffled
      base = ledger([{"o1", [50]}, {"o2", [50]}]) |> create("o1", "a1") |> create("o2", "a2")
      once = apply_reads(base, reads)
      twice = apply_reads(once, reads)
      reordered = apply_reads(base, Enum.shuffle(reads) ++ Enum.shuffle(reads))

      # One receipt per incoming payment URL, at the highest level read.
      expected =
        reads
        |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
        |> Enum.map(fn {aid, rs} -> {aid, Enum.max(rs)} end)
        |> Enum.filter(fn {_, r} -> r > 0 end)
        |> Enum.map(fn {aid, r} -> {url(w_school(), aid), r} end)
        |> Enum.sort()

      assert elem(summary(once), 0) == expected
      assert summary(once) == summary(twice)
      assert summary(once) == summary(reordered)
    end
  end

  property "P2: reconciliation is idempotent and order-insensitive" do
    p2()
  end

  test "P2 planted fault (receipt keyed by URL and read time) is caught" do
    assert_fault_caught(:p2_key_by_url_and_time, &p2/0)
  end

  defp p2_concurrent do
    check all(reads <- reads_for_two(), max_runs: 25) do
      base = ledger([{"o1", [50]}, {"o2", [50]}]) |> create("o1", "a1") |> create("o2", "a2")
      single = apply_reads(base, reads)
      w = world(ledger: base)

      observations =
        reads
        |> Enum.with_index()
        |> Enum.map(fn {{aid, r}, i} ->
          read_obs(base.attempts[aid], r, at: DateTime.add(t0(), i))
        end)

      # Two workers apply the same reads at once, each in its own order.
      [Enum.shuffle(observations), Enum.shuffle(observations)]
      |> Enum.map(fn obs ->
        Task.async(fn ->
          Enum.each(obs, &Store.transact(w.store, fn l -> Ledger.apply_observation(l, &1) end))
        end)
      end)
      |> Task.await_many()

      assert summary(Store.ledger(w.store)) |> elem(0) == summary(single) |> elem(0)
      assert summary(Store.ledger(w.store)) |> elem(1) == summary(single) |> elem(1)
      stop(w)
    end
  end

  property "P2: two concurrent workers applying the same reads give the same receipts and totals" do
    p2_concurrent()
  end

  # --- P3 ---------------------------------------------------------------------------------------

  defp p3 do
    check all(owed <- integer(2..100), r <- integer(1..(owed - 1))) do
      l = ledger([{"o1", [owed]}]) |> create("o1", "a1")
      o = l.obligations["o1"]
      before = Totals.applied(l, o)
      l = read(l, "a1", r)
      o = l.obligations["o1"]

      assert Totals.applied(l, o) == before + min(r, owed)
      assert Totals.outstanding(l, o) == Totals.owed(l, o) - Totals.applied(l, o)
      assert Totals.outstanding(l, o) > 0
      assert Totals.state(l, o) == :open
      assert l.attempts["a1"].state == :receiving

      again = read(l, "a1", r)
      assert Totals.view(again, "o1", :organiser) == Totals.view(l, "o1", :organiser)
      assert again.attempts["a1"].state == :receiving
    end
  end

  property "P3: a partial receipt is applied once, leaves the remainder outstanding and the obligation open" do
    p3()
  end

  test "P3 planted fault (paid on any receipt) is caught" do
    assert_fault_caught(:p3_paid_on_any_receipt, &p3/0)
  end

  test "P3 alternative planted fault (outstanding as owed − requested) is caught" do
    assert_fault_caught(:p3_outstanding_from_requested, &p3/0)
  end

  # --- P6 ---------------------------------------------------------------------------------------

  defp terminal(l, :expired, first), do: read(l, "a1", first, expired: true)
  defp terminal(l, :complete_early, first), do: read(l, "a1", first, closed: true)

  defp terminal(l, :failed, _first) do
    {:ok, l} = Ledger.record_payer_signal(l, "a1", :definite_failure, t0())

    {:ok, l, :failed} =
      Ledger.fail_attempt(l, "a1", read_obs(l.attempts["a1"], 0, at: DateTime.add(t0(), 60)))

    l
  end

  defp p6 do
    check all(
            owed <- integer(10..100),
            kind <- member_of([:expired, :complete_early, :failed]),
            first <- integer(0..5),
            late <- integer(6..(owed - 1))
          ) do
      l = ledger([{"o1", [owed]}]) |> create("o1", "a1") |> terminal(kind, first)
      state = l.attempts["a1"].state
      tally(kind)
      assert state in [:expired, :complete, :failed]

      l = read(l, "a1", late, expired: true, at: DateTime.add(t0(), 3600))
      o = l.obligations["o1"]
      assert l.attempts["a1"].state == state
      assert %{amount: ^late} = l.receipts[url(w_school(), "a1")]
      assert Totals.applied(l, o) == late
    end
  end

  property "P6: a receipt on a terminal attempt is still recorded and applied; the attempt does not move" do
    assert_reached([:expired, :complete_early, :failed], &p6/0)
  end

  test "P6 planted fault (skip reads of terminal attempts) is caught" do
    assert_fault_caught(:p6_skip_terminal, &p6/0)
  end

  # --- P7 ---------------------------------------------------------------------------------------

  defp p7 do
    check all(
            owed <- integer(2..100),
            partial <- integer(1..(owed - 1)),
            extra <- one_of([constant(0), integer(1..50)])
          ) do
      l =
        ledger([{"o1", [owed]}])
        |> create("o1", "a1")
        |> read("a1", partial, expired: true)
        |> create("o1", "a2")
        |> read("a2", owed - partial)
        |> read("a1", partial + extra, expired: true)

      o = l.obligations["o1"]
      applied = Totals.applied(l, o)
      excess = Totals.excess(l, o)
      assert applied <= Totals.owed(l, o)
      assert applied + excess == Totals.received(l, o)
      assert excess >= 0
      assert excess == extra
      tally(if excess > 0, do: :excess, else: :no_excess)

      if excess > 0,
        do: assert([%{obligation_id: "o1", excess: ^excess}] = Totals.excess_report(l, "c1"))

      assert Totals.outstanding(l, o) >= 0
    end
  end

  property "P7: applied is capped by owed; the rest is excess, reported to the collector" do
    assert_reached([:excess, :no_excess], &p7/0)
  end

  test "P7 planted fault (no cap) is caught" do
    assert_fault_caught(:p7_no_cap, &p7/0)
  end

  # --- P19 --------------------------------------------------------------------------------------

  defp p19 do
    check all(
            ours <- list_of(integer(0..40), min_length: 1, max_length: 3),
            foreign <- list_of(integer(1..40), max_length: 3),
            elsewhere <- list_of(integer(1..40), max_length: 2),
            match_mask <- list_of(boolean(), length: 3)
          ) do
      obligations = ours |> Enum.with_index(1) |> Enum.map(fn {_, i} -> {"o#{i}", [40]} end)
      l = ledger(obligations)

      l =
        ours
        |> Enum.with_index(1)
        |> Enum.reduce(l, fn {r, i}, l -> l |> create("o#{i}", "a#{i}") |> read("a#{i}", r) end)

      l =
        foreign
        |> Enum.with_index(1)
        |> Enum.reduce(l, fn {r, i}, l ->
          u = "https://d6.localhost:26006/incoming-payments/foreign-#{i}"
          ok!(Ledger.apply_observation(l, obs(u, :completed, r, incoming: r, source: "list")))
        end)

      l =
        elsewhere
        |> Enum.with_index(1)
        |> Enum.reduce(l, fn {r, i}, l ->
          u = "https://d7.localhost:26007/incoming-payments/elsewhere-#{i}"

          ok!(
            Ledger.apply_observation(
              l,
              obs(u, :completed, r, incoming: r, wallet: w_assoc(), source: "list")
            )
          )
        end)

      seen_on_wallet = Enum.sum(ours) + Enum.sum(foreign)
      os = Totals.obligations_of(l, "c1")

      assert Enum.sum(Enum.map(os, &Totals.received(l, &1))) + Totals.unmatched_total(l, "c1") ==
               seen_on_wallet

      assert Totals.collection(l, "c1").received == seen_on_wallet

      # Matching unmatched receipts to an obligation by hand moves them, never copies them.
      lm =
        Enum.zip([1..length(foreign)//1, foreign, match_mask])
        |> Enum.reduce(l, fn
          {i, _r, true}, l ->
            u = "https://d6.localhost:26006/incoming-payments/foreign-#{i}"
            tally(:matched)
            ok!(Ledger.match_receipt(l, u, "o1", nil, d0()))

          _, l ->
            l
        end)

      osm = Totals.obligations_of(lm, "c1")

      assert Enum.sum(Enum.map(osm, &Totals.received(lm, &1))) + Totals.unmatched_total(lm, "c1") ==
               seen_on_wallet

      assert Totals.collection(lm, "c1").received == seen_on_wallet
    end
  end

  property "P19: received over obligations plus unmatched receipts equals what the collector wallet received" do
    assert_reached([:matched], &p19/0)
  end

  test "P19 planted fault (drop receipts no attempt claims) is caught" do
    assert_fault_caught(:p19_drop_unmatched, &p19/0)
  end

  # Owner decision (8 Dec), Q8: on a wallet shared by two collections an unmatched receipt is held
  # on the wallet, in neither collection's totals, until the organiser assigns it to one;
  # conservation then holds per wallet.
  defp p19_shared do
    check all(
            ours <- list_of(integer(0..40), length: 2),
            foreign <- list_of(integer(1..40), min_length: 1, max_length: 3),
            assign_to <- member_of(["c1", "c2"])
          ) do
      l = ledger([{"o1", [40]}], cid: "c1")
      l = ledger([{"o2", [40]}], cid: "c2", ledger: l)
      [r1, r2] = ours
      l = l |> create("o1", "a1") |> read("a1", r1) |> create("o2", "a2") |> read("a2", r2)

      urls = for i <- 1..length(foreign), do: url(w_school(), "foreign-#{i}")

      l =
        Enum.zip(urls, foreign)
        |> Enum.reduce(l, fn {u, r}, l ->
          ok!(Ledger.apply_observation(l, obs(u, :completed, r, incoming: r, source: "list")))
        end)

      held = Enum.sum(foreign)
      assert Totals.held_total(l, w_school()) == held
      assert Totals.collection(l, "c1").received == r1
      assert Totals.collection(l, "c2").received == r2

      on_wallet = fn l ->
        Totals.collection(l, "c1").received + Totals.collection(l, "c2").received +
          Totals.held_total(l, w_school())
      end

      assert on_wallet.(l) == r1 + r2 + held

      # Assigning one moves it into that collection only; unassigning moves it back.
      [u | _] = urls
      [f | _] = foreign
      la = l |> Ledger.assign_receipt(u, assign_to, d0()) |> ok!()
      assert Totals.held_total(la, w_school()) == held - f
      assert Totals.unmatched_total(la, assign_to) == f
      assert on_wallet.(la) == on_wallet.(l)
      lu = la |> Ledger.unassign_receipt(u, Date.add(d0(), 1)) |> ok!()
      assert Totals.collection(lu, "c1") == Totals.collection(l, "c1")
      assert Totals.collection(lu, "c2") == Totals.collection(l, "c2")
    end
  end

  property "P19 (Q8): on a shared wallet unmatched receipts are held, then assigned; conservation per wallet" do
    p19_shared()
  end

  # --- P21 --------------------------------------------------------------------------------------

  defp p21 do
    check all(
            owed <- integer(3..100),
            high <- integer(2..(owed - 1)),
            low <- integer(0..(high - 1))
          ) do
      l = ledger([{"o1", [owed]}]) |> create("o1", "a1") |> read("a1", high)
      before = Totals.view(l, "o1", :collector)
      after_low = read(l, "a1", low)
      assert Totals.view(after_low, "o1", :collector) == before
      assert after_low.receipts == l.receipts
      assert {:lower_read_ignored, _, ^high, ^low} = hd(after_low.log)
    end
  end

  property "P21: a read lower than the stored receipt changes nothing and is logged" do
    p21()
  end

  test "P21 planted fault (replace with any value read) is caught" do
    assert_fault_caught(:p21_replace_with_any_value, &p21/0)
  end

  # Reconciliation through the mock adapter, end to end: reads and list results both apply.
  test "reconcile_collection reads every attempt and lists the wallet for unmatched receipts" do
    w = world(list: "all", ledger: ledger([{"o1", [25]}]))

    {:ok, a} =
      Payments.start_attempt(w.store, "o1",
        attempt_id: "a1",
        at: t0(),
        expires_at: DateTime.add(t0(), 3600)
      )

    :ok = Orchestrator.Provider.Mock.pay(w.mock, a.url, 10)

    :ok =
      Orchestrator.Provider.Mock.foreign_payment(
        w.mock,
        w_school(),
        "https://d6.localhost:26006/incoming-payments/x1",
        7
      )

    :ok = Payments.reconcile_collection(w.store, "c1")
    l = Store.ledger(w.store)
    assert Totals.collection(l, "c1").received == 17
    assert Totals.unmatched_total(l, "c1") == 7
    assert l.attempts["a1"].state == :receiving
    stop(w)
  end
end
