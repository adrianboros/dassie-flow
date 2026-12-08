defmodule Orchestrator.GateTest do
  @moduledoc """
  Tests the domain gate added for faults of its own that no earlier test caught
  (`evidence/s4-1d-gate.md`, "Faults of the gate's own"). Each names the fault it guards against.
  """
  use ExUnit.Case, async: true

  import Orchestrator.Test.Model
  alias Orchestrator.Domain.{Ledger, Totals}

  # Fault: a lost creation is bound by its attempt identifier from an observation on any wallet.
  test "an observation carrying a lost attempt's identifier on another wallet does not resolve it" do
    {:ok, l, _} =
      ledger([{"o1", [25]}])
      |> Ledger.reserve_attempt("o1", nil, %{
        id: "a1",
        at: t0(),
        expires_at: DateTime.add(t0(), 3600)
      })

    l =
      l
      |> Ledger.record_creation_result(
        "a1",
        {:error, %{"code" => "transport", "outcome" => "unknown"}}
      )
      |> ok!()

    other =
      obs(url(w_teacher(), "a1"), :open, 0,
        wallet: w_teacher(),
        attempt_id: "a1",
        incoming: 25,
        source: "list"
      )

    l2 = ok!(Ledger.apply_observation(l, other))
    assert %{state: :created, url: nil} = l2.attempts["a1"]

    mine = obs(url(w_school(), "a1"), :open, 0, attempt_id: "a1", incoming: 25, source: "list")
    l3 = ok!(Ledger.apply_observation(l2, mine))
    assert %{state: :open} = l3.attempts["a1"]
  end

  # Fault: a payer signal permits failing an attempt on an observation taken before the signal.
  test "an attempt is not failed on an observation older than the payer signal" do
    l = ledger([{"o1", [25]}]) |> create("o1", "a1")
    signal_at = DateTime.add(t0(), 600)
    l = l |> Ledger.record_payer_signal("a1", :definite_failure, signal_at) |> ok!()

    stale = read_obs(l.attempts["a1"], 0, at: DateTime.add(signal_at, -1))

    assert {:ok, l, {:not_failed, :observation_older_than_signal}} =
             Ledger.fail_attempt(l, "a1", stale)

    assert l.attempts["a1"].state == :open
    fresh = read_obs(l.attempts["a1"], 0, at: DateTime.add(signal_at, 1))
    assert {:ok, l, :failed} = Ledger.fail_attempt(l, "a1", fresh)
    assert l.attempts["a1"].state == :failed
  end

  # Fault: an observation for an attempt's URL reporting another wallet address is applied.
  test "an observation of an attempt's request that reports another wallet changes nothing" do
    l = ledger([{"o1", [25]}]) |> create("o1", "a1")
    a = l.attempts["a1"]
    misrouted = obs(a.url, :receiving, 10, wallet: w_teacher(), attempt_id: "a1", incoming: 25)
    l2 = ok!(Ledger.apply_observation(l, misrouted))
    assert l2.receipts == %{}
    assert l2.attempts["a1"].state == :open
    assert Totals.received(l2, l2.obligations["o1"]) == 0
    assert {:wallet_mismatch, _, "a1", _} = hd(l2.log)
  end

  # Fault: received ≥ requested is ignored unless the status says completed (Q12 rule).
  test "an active attempt whose request has received its amount is complete whatever the status says" do
    for status <- [:expired, :receiving, :open] do
      l = ledger([{"o1", [25]}]) |> create("o1", "a1")
      a = l.attempts["a1"]
      o = obs(a.url, status, 25, wallet: a.wallet_address, attempt_id: "a1", incoming: 25)
      l = ok!(Ledger.apply_observation(l, o))
      assert l.attempts["a1"].state == :complete, "status #{status}"
      assert Totals.state(l, l.obligations["o1"]) == :paid
    end
  end
end
