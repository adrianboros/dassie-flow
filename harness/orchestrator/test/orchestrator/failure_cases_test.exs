defmodule Orchestrator.FailureCasesTest do
  @moduledoc """
  F1, F3 and F4 end to end, through `Orchestrator.Payments` and the mock adapter: duplicate
  notifications, repeated polling, a partial payment, a request that expires, and a payment the
  orchestrator learns of after it recorded the attempt as expired each leave the totals right.
  The property tests check the same rules on generated cases (P1–P3, P5–P7, P15, P21); these
  show them on one worked case each, as a reader would follow it.
  """
  use ExUnit.Case, async: false

  import Orchestrator.Test.Model
  alias Orchestrator.Domain.Totals
  alias Orchestrator.{Payments, Provider, Store}
  alias Orchestrator.Provider.Mock

  setup do
    w = world(ledger: ledger([{"o1", [25]}]))
    on_exit(fn -> if Process.alive?(w.store), do: stop(w) end)
    %{w: w}
  end

  defp start(w, aid) do
    Payments.start_attempt(w.store, "o1",
      attempt_id: aid,
      at: Mock.now(w.mock),
      expires_at: DateTime.add(Mock.now(w.mock), 3600)
    )
  end

  defp totals(w) do
    l = Store.ledger(w.store)
    o = l.obligations["o1"]

    %{
      received: Totals.received(l, o),
      applied: Totals.applied(l, o),
      outstanding: Totals.outstanding(l, o),
      excess: Totals.excess(l, o),
      state: Totals.state(l, o),
      collection: Totals.collection(l, "c1").received
    }
  end

  defp attempt(w, aid), do: Store.ledger(w.store).attempts[aid]

  test "F4: the same notification delivered many times, in any order, changes nothing", %{w: w} do
    {:ok, a} = start(w, "a1")
    :ok = Mock.pay(w.mock, a.url, 10)
    {:ok, _} = Payments.reconcile_attempt(w.store, "a1")
    events = Provider.drain_events(Store.provider(w.store))
    assert Enum.any?(events, &(&1["event"] == "receivingRequest.observed"))
    before = totals(w)

    assert before == %{
             received: 10,
             applied: 10,
             outstanding: 15,
             excess: 0,
             state: :open,
             collection: 10
           }

    for e <- events ++ events ++ Enum.reverse(events), do: Payments.apply_event(w.store, e)
    assert totals(w) == before
    assert map_size(Store.ledger(w.store).receipts) == 1
  end

  test "F4: repeated polling of the same request changes nothing", %{w: w} do
    {:ok, a} = start(w, "a1")
    :ok = Mock.pay(w.mock, a.url, 10)
    {:ok, _} = Payments.reconcile_attempt(w.store, "a1")
    before = totals(w)

    for _ <- 1..5, do: {:ok, _} = Payments.reconcile_attempt(w.store, "a1")
    for _ <- 1..3, do: :ok = Payments.reconcile_collection(w.store, "c1")

    assert totals(w) == before
    assert attempt(w, "a1").state == :receiving
  end

  test "F3: a partial payment is credited once; the remainder stays due and a new request asks for it",
       %{w: w} do
    {:ok, a} = start(w, "a1")
    :ok = Mock.pay(w.mock, a.url, 10)
    {:ok, _} = Payments.reconcile_attempt(w.store, "a1")
    assert attempt(w, "a1").state == :receiving
    assert %{received: 10, applied: 10, outstanding: 15, state: :open} = totals(w)

    # It expires with the partial kept.
    :ok = Mock.force_expire(w.mock, a.url)
    {:ok, _} = Payments.reconcile_attempt(w.store, "a1")
    assert attempt(w, "a1").state == :expired
    assert %{received: 10, applied: 10, outstanding: 15, state: :open} = totals(w)

    # The replacement asks for the remainder, not for the old amount.
    {:ok, b} = start(w, "a2")
    assert b.requested == 15
    :ok = Mock.pay(w.mock, b.url, 15)
    :ok = Payments.reconcile_collection(w.store, "c1")
    assert attempt(w, "a2").state == :complete

    assert totals(w) == %{
             received: 25,
             applied: 25,
             outstanding: 0,
             excess: 0,
             state: :paid,
             collection: 25
           }
  end

  test "F1: a request that expires before anything is paid leaves nothing owed paid and nothing orphaned",
       %{w: w} do
    {:ok, a} = start(w, "a1")
    :ok = Mock.force_expire(w.mock, a.url)
    :ok = Payments.reconcile_collection(w.store, "c1")
    assert attempt(w, "a1").state == :expired
    assert %{received: 0, applied: 0, outstanding: 25, state: :open} = totals(w)

    {:ok, b} = start(w, "a2")
    assert b.requested == 25
    l = Store.ledger(w.store)

    for u <- Mock.created_urls(w.mock),
        do: assert(length(Enum.filter(Map.values(l.attempts), &(&1.url == u))) == 1)
  end

  test "F1: a payment learned of after its attempt was recorded expired still counts, once, and the excess is flagged",
       %{w: w} do
    {:ok, a} = start(w, "a1")
    :ok = Mock.force_expire(w.mock, a.url)
    {:ok, _} = Payments.reconcile_attempt(w.store, "a1")
    assert attempt(w, "a1").state == :expired

    {:ok, b} = start(w, "a2")
    :ok = Mock.pay(w.mock, b.url, 25)
    {:ok, _} = Payments.reconcile_attempt(w.store, "a2")
    assert %{received: 25, state: :paid} = totals(w)

    # The node in fact received the first request's payment; the orchestrator learns it late.
    :ok = Mock.set_received(w.mock, a.url, 25)
    :ok = Payments.reconcile_collection(w.store, "c1")
    :ok = Payments.reconcile_collection(w.store, "c1")

    assert attempt(w, "a1").state == :expired

    assert totals(w) == %{
             received: 50,
             applied: 25,
             outstanding: 0,
             excess: 25,
             state: :paid,
             collection: 50
           }

    l = Store.ledger(w.store)
    assert [%{obligation_id: "o1", excess: 25}] = Totals.excess_report(l, "c1")
    assert Enum.any?(l.log, &match?({:late_receipt, _, "a1", 25}, &1))
  end
end
