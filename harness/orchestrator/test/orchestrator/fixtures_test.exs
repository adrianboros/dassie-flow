defmodule Orchestrator.FixturesTest do
  @moduledoc """
  The fixtures as seed data: every file loads unchanged, the seeded obligations agree with the
  domain's own schedule rule (P10), the expected totals of the trip, the split and the fundraiser
  come out of a replay through the mock adapter, and the scripted failure cases replay step by step.
  """
  use ExUnit.Case, async: false

  alias Orchestrator.Domain.{Ledger, Schedule, Totals}
  alias Orchestrator.Fixtures
  alias Orchestrator.Store
  alias Orchestrator.Test.Replay

  setup_all do
    %{set: Fixtures.load()}
  end

  test "every fixture file seeds, unchanged", %{set: set} do
    assert map_size(set.files) == 10
    l = Fixtures.seed(Ledger.new(), set)
    assert map_size(l.obligations) == 90
    assert map_size(l.collections) == map_size(set.by["collections"])

    for f <- Path.wildcard(Path.join(Fixtures.default_dir(), "*.json")) do
      assert {:ok, _} = f |> File.read!() |> Jason.decode()
    end
  end

  test "each seeded schedule is what the domain's schedule rule builds, and sums to owed (P10)",
       %{set: set} do
    l = Fixtures.seed(Ledger.new(), set)

    for o <- Map.values(l.obligations) do
      c = l.collections[o.collection_id]
      option = Enum.find(c.schedule_options, &(&1.id == o.schedule_option))
      owed = Totals.owed(l, o)
      assert Enum.sum(Enum.map(o.schedule, & &1.amount)) == owed, o.id

      built =
        Schedule.build(
          option.parts,
          owed,
          c.starts_with_signup_payment,
          o.accepted_on || o.issued_on
        )

      assert built == o.schedule, "#{o.id}: built #{inspect(built)}"
    end
  end

  for file <-
        ~w(d2-school-trip.json d3-split.json d10-fundraiser.json s3-chain-trip.json s3-chain-deposit.json) do
    test "replaying #{file} gives its expected totals", %{set: set} do
      doc = set.files[unquote(file)]
      cid = hd(doc["collections"])["id"]
      w = Replay.world(set, [cid])
      events = Replay.events(doc)

      Enum.reduce(Enum.sort_by(doc["expectations"], & &1["afterOrder"]), events, fn e, events ->
        {now, later} = Enum.split_with(events, &(elem(&1, 0) <= e["afterOrder"]))
        Enum.each(now, &Replay.run_event(w, set, &1))
        Replay.check_expectation(Store.ledger(w.store), cid, e)
        later
      end)

      Replay.stop(w)
    end
  end

  @cases_doc "failure-cases.json"

  for id <-
        ~w(case-f1-expiry case-f1-late-receipt case-f3-partial case-f4-duplicate-receipt case-lower-read case-close case-excess case-two-guardians) do
    test "scripted case #{id} replays as written", %{set: set} do
      c = Enum.find(set.files[@cases_doc]["cases"], &(&1["id"] == unquote(id)))
      w = Replay.world(set, ["cases", "cases-close"])
      Replay.run_case(w, c)
      Replay.stop(w)
    end
  end

  test "every scripted case is replayed", %{set: set} do
    ids = Enum.map(set.files[@cases_doc]["cases"], & &1["id"])
    assert length(ids) == 8
  end

  # The winter-camp reads (schedules.json), corrected by the gate (Q10): each request asks for an
  # amount the rules produce, and the money fills the schedule oldest first (P15, P18).
  test "schedules.json: the camp reads replay with requests the rules produce", %{set: set} do
    w = Replay.world(set, ["camp-on", "camp-off"], ~U[2026-12-10 09:00:00Z])
    at = ~U[2026-12-10 09:00:00Z]
    reads = fn oid -> set.by["obligations"][oid]["simulation"]["reads"] end

    for {oid, amount} <- [{"o-camp-on-a", :due_now}, {"o-camp-off-a", :outstanding}] do
      [r] = reads.(oid)

      {:ok, a} =
        Orchestrator.Payments.start_attempt(w.store, oid,
          attempt_id: r["attempt"],
          at: at,
          expires_at: DateTime.add(at, 86_400),
          amount: amount
        )

      assert a.requested == String.to_integer(r["requested"]), oid
      Replay.observe(w, a, r["status"], String.to_integer(r["receivedAmount"]))
      assert Store.ledger(w.store).attempts[a.id].state == Replay.attempt_state(r["status"])
    end

    l = Store.ledger(w.store)
    fill = fn oid -> l |> Totals.schedule_fill(l.obligations[oid]) |> Enum.map(& &1.filled) end
    assert fill.("o-camp-on-a") == [30_000_000_000, 0, 0]
    assert fill.("o-camp-off-a") == [30_000_000_000, 15_000_000_000, 0]
    Replay.stop(w)
  end
end
