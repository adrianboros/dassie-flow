defmodule Orchestrator.OwnerDecisionsTest do
  @moduledoc """
  The project owner's decisions of 8 Dec 2026 on the questions the domain build left open
  (`../OPEN_QUESTIONS.md`, now rules in `notes/money-rules.md`), and the gate's fixes from its
  review: each as the act it allows or refuses.
  """
  use ExUnit.Case, async: false
  use ExUnitProperties

  import Orchestrator.Test.Model
  alias Orchestrator.Domain.{Ledger, Totals}

  defp inst(parts), do: [options: [%{id: "inst", parts: parts}], option: "inst"]

  @parts [
    %{weight: 1, due: ~D[2026-12-12]},
    %{weight: 1, due: ~D[2026-12-19]},
    %{weight: 1, due: ~D[2026-12-26]}
  ]

  defp attrs(id, today),
    do: %{
      id: id,
      at: DateTime.new!(today, ~T[09:00:00], "Etc/UTC"),
      today: today,
      expires_at: DateTime.new!(Date.add(today, 1), ~T[09:00:00], "Etc/UTC"),
      amount: :due_now
    }

  # --- Q3: due on the day -----------------------------------------------------------------------

  test "Q3: a scheduled amount is due on its due date, not only after it" do
    l = ledger([{"o1", [90]}], inst(@parts))
    o = l.obligations["o1"]
    assert Totals.due_now(l, o, ~D[2026-12-11]) == 0
    assert Totals.due_now(l, o, ~D[2026-12-12]) == 30
    assert Totals.due_now(l, o, ~D[2026-12-19]) == 60
    assert Ledger.reminder_eligible?(l, "o1", ~D[2026-12-12])
    refute Ledger.reminder_eligible?(l, "o1", ~D[2026-12-11])
  end

  # --- Q4: cancelled obligations accept attempts for what is due --------------------------------

  property "Q4: a cancelled obligation accepts an attempt for exactly what fell due by the cancellation" do
    check all(
            cancel_after <- integer(-2..20),
            today_after <- integer(0..30),
            paid <- integer(0..40)
          ) do
      cancelled_on = Date.add(~D[2026-12-10], cancel_after)
      today = Date.add(cancelled_on, today_after)
      l = ledger([{"o1", [90]}], inst(@parts))
      l = if paid > 0, do: l |> create("o1", "p1") |> read("p1", paid, expired: true), else: l
      l = l |> Ledger.cancel("o1", cancelled_on) |> ok!()

      due_by_cancel =
        @parts
        |> Enum.zip([30, 30, 30])
        |> Enum.filter(fn {p, _} -> Date.compare(p.due, cancelled_on) != :gt end)
        |> Enum.map(&elem(&1, 1))
        |> Enum.sum()

      expected = max(due_by_cancel - paid, 0)

      for choice <- [:due_now, :outstanding] do
        case Ledger.reserve_attempt(l, "o1", nil, %{attrs("a1", today) | amount: choice}) do
          {:ok, _, a} -> assert a.requested == expected
          {:error, :nothing_due} -> assert expected == 0
        end
      end
    end
  end

  # --- Q5: cancel with an active attempt --------------------------------------------------------

  test "Q5: an obligation may be cancelled while an attempt is active; the attempt runs on and its receipt applies" do
    l = ledger([{"o1", [25]}]) |> create("o1", "a1")
    l = l |> Ledger.cancel("o1", d0()) |> ok!()
    assert l.obligations["o1"].state == :cancelled
    assert l.attempts["a1"].state == :open
    l = read(l, "a1", 10)
    assert l.attempts["a1"].state == :receiving
    assert Totals.applied(l, l.obligations["o1"]) == 10
    l = read(l, "a1", 25)
    assert l.attempts["a1"].state == :complete
    assert Totals.applied(l, l.obligations["o1"]) == 25
  end

  # --- Q6: no negative owed; waived to zero is paid ---------------------------------------------

  test "Q6: a waiver or adjustment below zero is refused; waived to exactly zero is paid" do
    l = ledger([{"o1", [25]}])

    assert {:error, :owed_below_zero} =
             Ledger.add_waiver(l, "o1", %{id: "w1", amount: 26, on: d0()})

    assert {:error, :owed_below_zero} =
             Ledger.add_adjustment(l, "o1", %{id: "j1", amount: -26, on: d0()})

    l = l |> Ledger.add_waiver("o1", %{id: "w1", amount: 25, on: d0()}) |> ok!()
    assert Totals.owed(l, l.obligations["o1"]) == 0
    assert Totals.state(l, l.obligations["o1"]) == :paid
    assert {:error, :nothing_due} = Ledger.reserve_attempt(l, "o1", nil, attrs("a1", d0()))
  end

  # --- Q7: leg attempts ask for outstanding only ------------------------------------------------

  defp split do
    legs = [
      %{id: "school", collector: collector(:school, w_school_xrp())},
      %{id: "gift", collector: collector(:association, w_assoc())}
    ]

    line = %{id: "l1", amount: 30, shares: %{"school" => 25, "gift" => 5}}
    ledger([{"o1", [line]}], legs: legs, asset: xrp(), kind: :split)
  end

  test "Q7: on a leg of a split an attempt asks for the leg's outstanding; due now is refused" do
    l = split()

    assert {:error, :due_now_outside_splits_only} =
             Ledger.reserve_attempt(l, "o1", "school", attrs("a1", d0()))

    assert {:ok, _, %{requested: 25}} =
             Ledger.reserve_attempt(l, "o1", "school", %{attrs("a1", d0()) | amount: :outstanding})
  end

  test "Q4 × Q7: what is due on a leg of a cancelled split is left to the owner" do
    l = split() |> Ledger.cancel("o1", d0()) |> ok!()

    assert {:error, {:owner_question, :cancelled_split_leg}} =
             Ledger.reserve_attempt(l, "o1", "school", %{attrs("a1", d0()) | amount: :outstanding})
  end

  # --- Q8 (also P19 (Q8) in the reconciliation properties) --------------------------------------

  test "Q8: an unclaimed receipt on a wallet shared by two collections is held on the wallet" do
    l = ledger([{"o1", [25]}], cid: "c1")
    l = ledger([{"o2", [25]}], cid: "c2", ledger: l)
    u = "https://d6.localhost:26006/incoming-payments/nobody"
    l = ok!(Ledger.apply_observation(l, obs(u, :completed, 5, incoming: 5, source: "list")))
    assert %{collection_id: nil, amount: 5} = l.receipts[u]
    assert Totals.held_total(l, w_school()) == 5
    assert Totals.collection(l, "c1").received == 0
    assert Totals.collection(l, "c2").received == 0
    assert {:error, :receipt_held_on_wallet} = Ledger.match_receipt(l, u, "o1", nil, d0())
    l = l |> Ledger.assign_receipt(u, "c2", d0()) |> ok!()
    l = l |> Ledger.match_receipt(u, "o2", nil, d0()) |> ok!()
    assert Totals.applied(l, l.obligations["o2"]) == 5
    assert {:error, :receipt_matched} = Ledger.unassign_receipt(l, u, d0())
  end

  # --- Q11 ---------------------------------------------------------------------------------------

  test "Q11: a closed collection takes no new obligations" do
    l = ledger([]) |> Ledger.close_collection("c1", t0()) |> ok!()
    l = l |> Ledger.put_obligation(obligation("o1", "c1", [25])) |> ok!()
    assert {:error, :collection_closed} = Ledger.issue(l, "o1", d0())
  end

  # --- the gate's review fixes -----------------------------------------------------------------

  test "amounts are integers: a fractional waiver or line is refused" do
    l = ledger([{"o1", [25]}])

    assert_raise FunctionClauseError, fn ->
      # apply/3: a literal float here is a compile-time type warning, which is the point
      apply(Ledger, :add_waiver, [l, "o1", %{id: "w1", amount: 2.5, on: d0()}])
    end

    l = l |> Ledger.put_obligation(obligation("o2", "c1", [12.5])) |> ok!()
    assert {:error, {:invalid_amount, _}} = Ledger.issue(l, "o2", d0())
  end

  test "a split line whose shares do not sum to its amount is refused at issue (P11)" do
    legs = [
      %{id: "school", collector: collector(:school, w_school_xrp())},
      %{id: "gift", collector: collector(:association, w_assoc())}
    ]

    l = ledger([], legs: legs, asset: xrp(), kind: :split)

    line = %{
      id: "l1",
      amount: 30,
      shares: %{"school" => 25, "gift" => 4},
      label: "x",
      participant: nil
    }

    o = %{obligation("o1", "c1", []) | lines: [line]}
    l = l |> Ledger.put_obligation(o) |> ok!()
    assert {:error, {:shares_do_not_sum, "l1"}} = Ledger.issue(l, "o1", d0())
  end

  test "an observation in another asset or scale changes nothing and is logged" do
    l = ledger([{"o1", [25]}]) |> create("o1", "a1")
    a = l.attempts["a1"]

    wrong =
      obs(a.url, :receiving, 10,
        wallet: a.wallet_address,
        incoming: 25,
        asset: %{code: "USD", scale: 2}
      )

    l2 = ok!(Ledger.apply_observation(l, wrong))
    assert l2.receipts == %{}
    assert l2.attempts["a1"].state == :open
    assert {:asset_mismatch, _, "a1", %{code: "USD", scale: 2}} = hd(l2.log)
  end

  test "a reminder is recorded only if still eligible in the same store step (P20)" do
    today = ~D[2026-12-20]
    l = ledger([{"o1", [25]}])
    assert {:ok, _} = Ledger.record_reminder(l, "o1", today, t0())
    l = create(l, "o1", "a1")
    assert {:error, :not_eligible} = Ledger.record_reminder(l, "o1", today, t0())
  end
end
