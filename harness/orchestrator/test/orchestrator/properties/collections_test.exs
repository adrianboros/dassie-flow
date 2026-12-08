defmodule Orchestrator.Properties.CollectionsTest do
  @moduledoc "P9, P11, P12, P14 of notes/money-rules.md §6, each with its planted fault."
  use ExUnit.Case, async: false
  use ExUnitProperties

  import Orchestrator.Test.Model
  alias Orchestrator.Domain.{Collection, Ledger, Totals}

  # --- P9 ---------------------------------------------------------------------------------------

  defp p9 do
    check all(
            amount <- integer(1..100),
            r <- integer(1..100),
            kinds <-
              member_of(
                for a <- [:school, :teacher, :parent],
                    b <- [:school, :teacher, :parent],
                    c <- [:school, :teacher, :parent],
                    Enum.uniq([a, b, c]) == [a, b, c],
                    do: [a, b, c]
              )
          ) do
      # Two collections, different collectors, equal amounts, attempts created at the same moment.
      l = ledger([{"o1", [amount]}], cid: "c1", collector: collector(:school, w_school()))

      l =
        ledger([{"o2", [amount]}],
          cid: "c2",
          collector: collector(:teacher, w_teacher()),
          ledger: l
        )

      l = l |> create("o1", "a-1") |> create("o2", "a-2")
      before = Totals.collection(l, "c1")

      l = read(l, "a-2", min(r, amount))
      assert Totals.collection(l, "c1") == before
      assert Totals.collection(l, "c2").received == min(r, amount)

      # Switching the collector of a draft collection to each kind: its receipts are those at
      # that wallet, and only those.
      wallets = %{school: w_school(), teacher: w_teacher(), parent: w_parent()}

      for kind <- kinds do
        c = collection("v", collector: collector(:school, w_school()))
        lv = Ledger.new() |> Ledger.put_collection(c) |> ok!()
        lv = lv |> Ledger.set_collector("v", nil, collector(kind, wallets[kind])) |> ok!()
        lv = lv |> Ledger.open_collection("v", t0()) |> ok!()
        lv = add_obligation(lv, obligation("ov", "v", [amount]))
        {lv, a} = create_a(lv, "ov", "av")
        assert a.wallet_address == wallets[kind]

        lv = read(lv, "av", min(r, amount))

        lv =
          for {other, w} <- wallets, other != kind, reduce: lv do
            lv ->
              u = url(w, "elsewhere-#{other}")

              ok!(
                Ledger.apply_observation(
                  lv,
                  obs(u, :completed, r, wallet: w, incoming: r, source: "list")
                )
              )
          end

        assert Totals.collection(lv, "v").received == min(r, amount)

        assert Enum.all?(
                 Map.values(lv.receipts),
                 &(&1.collection_id != "v" or &1.wallet_address == wallets[kind])
               )
      end
    end
  end

  property "P9: a receipt counts only for the collection whose collector wallet it is on" do
    p9()
  end

  test "P9 planted fault (match receipts by amount and time) is caught" do
    assert_fault_caught(:p9_match_by_amount_and_time, &p9/0)
  end

  # --- P11 --------------------------------------------------------------------------------------

  defp split_gen do
    gen all(
          n_legs <- integer(2..3),
          lines <- list_of(list_of(integer(1..30), length: n_legs), min_length: 1, max_length: 3)
        ) do
      {n_legs, lines}
    end
  end

  defp split_ledger(n_legs, lines) do
    leg_wallets = [w_school_xrp(), w_assoc(), "https://d8.localhost:26008/pay/xrp"]

    legs =
      for i <- 1..n_legs,
          do: %{
            id: "leg#{i}",
            collector: %{
              id: "c-leg#{i}",
              kind: :school,
              wallet_address: Enum.at(leg_wallets, i - 1)
            }
          }

    obligation_lines =
      lines
      |> Enum.with_index(1)
      |> Enum.map(fn {shares, j} ->
        share_map = shares |> Enum.with_index(1) |> Map.new(fn {s, i} -> {"leg#{i}", s} end)
        %{id: "l#{j}", amount: Enum.sum(shares), shares: share_map}
      end)

    ledger([{"o1", obligation_lines}], legs: legs, asset: xrp(), kind: :split)
  end

  defp p11 do
    check all(
            {n_legs, lines} <- split_gen(),
            paid_leg <- integer(1..n_legs),
            partial? <- boolean(),
            pay_others? <- boolean()
          ) do
      l = split_ledger(n_legs, lines)
      o = l.obligations["o1"]

      for line <- o.lines, do: assert(Enum.sum(Map.values(line.shares)) == line.amount)

      legs = Enum.map(1..n_legs, &"leg#{&1}")
      before = Map.new(legs, &{&1, Totals.outstanding(l, o, &1)})
      leg = "leg#{paid_leg}"
      {l, a} = create_a(l, "o1", "a1", leg: leg)
      amount = if partial? and a.requested > 1, do: a.requested - 1, else: a.requested

      l =
        l
        |> Ledger.apply_observation(
          obs(a.url, if(amount == a.requested, do: :completed, else: :receiving), amount,
            wallet: a.wallet_address,
            incoming: a.requested,
            asset: xrp()
          )
        )
        |> ok!()

      o = l.obligations["o1"]
      assert Totals.applied(l, o, leg) == amount

      for other <- legs, other != leg do
        assert Totals.outstanding(l, o, other) == before[other]
        assert Totals.applied(l, o, other) == 0
      end

      # Then, sometimes, every other leg is paid in full: O is paid only if every leg is.
      l =
        if pay_others? do
          for {other, i} <- Enum.with_index(legs, 1), other != leg, reduce: l do
            l ->
              # One active attempt per (obligation, leg): another leg may start while this
              # leg's attempt is still active (P4).
              assert {:ok, _, _} =
                       Ledger.reserve_attempt(l, "o1", other, %{
                         id: "b#{i}",
                         at: t0(),
                         expires_at: DateTime.add(t0(), 60)
                       })

              {l, b} = create_a(l, "o1", "b#{i}", leg: other)

              l
              |> Ledger.apply_observation(
                obs(b.url, :completed, b.requested,
                  wallet: b.wallet_address,
                  incoming: b.requested,
                  asset: xrp()
                )
              )
              |> ok!()
          end
        else
          l
        end

      o = l.obligations["o1"]
      all_zero? = Enum.all?(legs, &(Totals.outstanding(l, o, &1) == 0))
      tally(if all_zero?, do: :all_legs_paid, else: :some_leg_open)
      assert Totals.state(l, o) == if(all_zero?, do: :paid, else: :open)
    end
  end

  property "P11: in a split, legs are independent and O is paid iff every leg is" do
    assert_reached([:all_legs_paid, :some_leg_open], &p11/0)
  end

  test "P11 planted fault (a leg's receipt applied to the whole obligation) is caught" do
    assert_fault_caught(:p11_leg_receipt_to_whole_obligation, &p11/0)
  end

  # --- P12 --------------------------------------------------------------------------------------

  defp p12 do
    check all(
            pledges <- list_of(integer(1..50), min_length: 1, max_length: 5),
            target <- integer(10..100),
            unmatched <- integer(0..60),
            over <- integer(0..20)
          ) do
      l = ledger([], kind: :fundraiser, target: target)
      before = Totals.progress(l, "c1")

      l =
        pledges
        |> Enum.with_index(1)
        |> Enum.reduce(l, fn {p, i}, l ->
          l = add_obligation(l, obligation("o#{i}", "c1", [p]))
          assert Totals.progress(l, "c1") == before
          l
        end)

      # Each pledge is paid in full, one after another, the first with `over` beyond its pledge;
      # every unit received is progress (owner decision, 8 Dec), and is still excess for the
      # obligation (P7). Crossing the target changes nothing else.
      l =
        pledges
        |> Enum.with_index(1)
        |> Enum.reduce(l, fn {p, i}, l ->
          prev = Totals.progress(l, "c1")
          sent = if i == 1, do: p + over, else: p
          l = l |> create("o#{i}", "a#{i}") |> read("a#{i}", sent)
          assert Totals.progress(l, "c1") == prev + sent
          assert Totals.excess(l, l.obligations["o#{i}"]) == sent - p
          assert l.collections["c1"].state == :open
          if prev < target and prev + sent >= target, do: tally(:crossed_target)
          if sent > p, do: tally(:beyond_pledge)
          l
        end)

      l =
        if unmatched > 0,
          do:
            ok!(
              Ledger.apply_observation(
                l,
                obs(url(w_school(), "gift"), :completed, unmatched,
                  incoming: unmatched,
                  source: "list"
                )
              )
            ),
          else: l

      os = Totals.obligations_of(l, "c1")
      expected = Enum.sum(Enum.map(os, &Totals.received(l, &1))) + Totals.unmatched_total(l, "c1")
      assert Totals.progress(l, "c1") == expected
      assert Totals.collection(l, "c1").target_reached == expected >= target
      assert l.collections["c1"].state == :open

      # A new pledge after the target can still be paid and counts.
      l =
        add_obligation(l, obligation("late", "c1", [5]))
        |> create("late", "a-late")
        |> read("a-late", 5)

      assert Totals.progress(l, "c1") == expected + 5
    end
  end

  property "P12: progress is every receipt, beyond a pledge too, plus unmatched; pledges are not progress; the target blocks nothing" do
    assert_reached([:crossed_target, :beyond_pledge], &p12/0)
  end

  test "P12 planted fault (progress capped at applied, so money beyond a pledge is left out) is caught" do
    assert_fault_caught(:p12_cap_progress_at_applied, &p12/0)
  end

  test "P12 planted fault (pledges counted as progress) is caught" do
    assert_fault_caught(:p12_pledges_as_progress, &p12/0)
  end

  test "P12 alternative planted fault (close the collection when progress reaches the target) is caught" do
    assert_fault_caught(:p12_close_at_target, &p12/0)
  end

  # --- P14 --------------------------------------------------------------------------------------

  defp p14 do
    check all(kind <- member_of([:teacher, :parent]), amount <- integer(1..50)) do
      l = ledger([{"o1", [amount]}], collector: collector(:school, w_school()))
      c = l.collections["c1"]
      wallets = %{teacher: w_teacher(), parent: w_parent()}

      _ = Ledger.set_collector(l, "c1", nil, collector(kind, wallets[kind]))

      l =
        with {:ok, l2} <- Ledger.set_collector(l, "c1", nil, collector(kind, wallets[kind])),
             do: l2,
             else: (_ -> l)

      c2 = l.collections["c1"]
      assert Collection.wallets_of_record(c2) == Collection.wallets_of_record(c)
      assert c2.asset == c.asset and c2.schedule_options == c.schedule_options
      assert c2.collector == c.collector

      {_, a} = create_a(l, "o1", "a1")
      assert a.wallet_address == w_school()
    end
  end

  property "P14: an open collection's collector wallet, asset and options never change" do
    p14()
  end

  test "P14 planted fault (collector changed on an open collection) is caught" do
    assert_fault_caught(:p14_collector_change_after_open, &p14/0)
  end
end
