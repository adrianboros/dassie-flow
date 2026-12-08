defmodule Orchestrator.Domain.Totals do
  @moduledoc """
  Every amount the money rules define, recomputed from lines, waivers, adjustments and receipts at
  each call (`notes/money-rules.md` §1 "Nothing stored that can be derived", §3, §5).

  For an obligation O and a leg L (`nil` outside a split):

  - owed(O, L) = lines' amounts for L − active waivers naming L + adjustments naming L
  - received(O, L) = sum of the amounts of O's distinct receipts for L
  - applied(O, L) = min(received, owed); excess = received − applied; outstanding = owed − applied
  - O-level amounts are sums over its legs; an issued O is `paid` iff outstanding(O) = 0 (owed is
    never negative; an obligation waived to zero is paid: owner decision, 8 Dec)
  """

  import Orchestrator.PlantedFault

  alias Orchestrator.Domain.{Collection, ContributionObligation, Schedule, SettlementRecord}

  def legs(ledger, %ContributionObligation{collection_id: cid}),
    do: Collection.leg_ids(Map.fetch!(ledger.collections, cid))

  def owed(_ledger, %ContributionObligation{} = o, leg) do
    lines = o.lines |> Enum.map(&ContributionObligation.line_amount(&1, leg)) |> Enum.sum()
    adjustments = o.adjustments |> Enum.filter(&(&1.leg == leg)) |> Enum.map(& &1.amount)

    waivers =
      planted :p13_waiver_as_receipt do
        0
      else
        o |> ContributionObligation.active_waivers() |> leg_sum(leg)
      end

    lines - waivers + Enum.sum(adjustments)
  end

  def received(ledger, %ContributionObligation{} = o, leg) do
    from_receipts =
      ledger.receipts
      |> Map.values()
      |> Enum.filter(&belongs?(ledger, &1, o, leg))
      |> Enum.map(& &1.amount)
      |> Enum.sum()

    planted :p13_waiver_as_receipt do
      from_receipts + (o |> ContributionObligation.active_waivers() |> leg_sum(leg))
    else
      from_receipts
    end
  end

  defp leg_sum(items, leg),
    do: items |> Enum.filter(&(&1.leg == leg)) |> Enum.map(& &1.amount) |> Enum.sum()

  defp belongs?(ledger, %SettlementRecord{} = r, o, leg) do
    case r do
      %{matched_to: %{obligation_id: oid, leg: l}} ->
        oid == o.id and leg_matches?(l, leg)

      %{attempt_id: nil} ->
        false

      %{attempt_id: aid} ->
        case Map.get(ledger.attempts, aid) do
          nil -> false
          a -> a.obligation_id == o.id and leg_matches?(a.leg, leg)
        end
    end
  end

  defp leg_matches?(a, b) do
    planted :p11_leg_receipt_to_whole_obligation do
      _ = {a, b}
      true
    else
      a == b
    end
  end

  def applied(ledger, %ContributionObligation{} = o, leg) do
    computed =
      planted :p7_no_cap do
        received(ledger, o, leg)
      else
        min(received(ledger, o, leg), owed(ledger, o, leg))
      end

    planted :p16_cache_applied do
      # apply/3: the cache is not a field of the struct (it exists only under this fault)
      case apply(Map, :get, [o, :cached_applied]) do
        nil -> computed
        cache -> Map.get(cache, leg, computed)
      end
    else
      computed
    end
  end

  def excess(ledger, o, leg), do: received(ledger, o, leg) - applied(ledger, o, leg)

  def outstanding(ledger, o, leg) do
    planted :p3_outstanding_from_requested do
      requested =
        ledger.attempts
        |> Map.values()
        |> Enum.filter(&(&1.obligation_id == o.id and &1.leg == leg and &1.state != :failed))
        |> Enum.map(& &1.requested)
        |> Enum.sum()

      max(owed(ledger, o, leg) - requested, 0)
    else
      owed(ledger, o, leg) - applied(ledger, o, leg)
    end
  end

  for f <- [:owed, :received, :applied, :excess, :outstanding] do
    @doc "#{f}(O): the sum of #{f}(O, L) over O's legs."
    def unquote(f)(ledger, %ContributionObligation{} = o) do
      ledger |> legs(o) |> Enum.map(&unquote(f)(ledger, o, &1)) |> Enum.sum()
    end
  end

  @doc """
  O is paid iff outstanding(O) = 0 (P13). Owed is never negative (waivers and adjustments below
  zero are refused), and an obligation waived to exactly zero counts as settled: owner decision
  (8 Dec), which replaced the earlier "owed(O) > 0 and".
  """
  def paid?(ledger, o) do
    planted :p13_paid_needs_owed do
      owed(ledger, o) > 0 and outstanding(ledger, o) == 0
    else
      outstanding(ledger, o) == 0
    end
  end

  @doc "The obligation's state: the stored one, with `:open` shown as `:paid` when the numbers say so."
  def state(ledger, %ContributionObligation{state: :open} = o),
    do: if(paid?(ledger, o), do: :paid, else: :open)

  def state(_ledger, %ContributionObligation{state: s}), do: s

  @doc """
  The obligation's schedule as it stands: the schedule built at issue, with upward adjustments
  added to the latest scheduled amount (owner decision, 8 Dec) and what waivers and downward
  adjustments took off owed(O) taken off the latest scheduled amounts first (owner decision,
  8 Dec, Q9). Adding before taking off makes the result independent of the order of the records,
  and the schedule sums to owed(O) because owed is never negative (inference).
  """
  def schedule(_ledger, %ContributionObligation{schedule: schedule} = o) do
    from_records(schedule, o.waivers, o.adjustments, fn _ -> true end)
  end

  @doc """
  The schedule of one leg of a split (owner decision, 8 Dec: each leg of a cancelled split accepts
  attempts for what is already due on it, independently). A leg has no stored schedule; its
  schedule is the obligation's schedule option applied to the leg's share of the lines, built as
  the obligation's own was at issue, then the leg's waivers and adjustments taken off or added in
  the same way (inference from that decision). `nil` is the obligation's own schedule.
  """
  def schedule(ledger, %ContributionObligation{} = o, nil), do: schedule(ledger, o)

  def schedule(ledger, %ContributionObligation{} = o, leg) do
    c = Map.fetch!(ledger.collections, o.collection_id)
    option = Enum.find(c.schedule_options, &(&1.id == o.schedule_option))
    share = o.lines |> Enum.map(&ContributionObligation.line_amount(&1, leg)) |> Enum.sum()

    built =
      if option,
        do: Schedule.build(option.parts, share, c.starts_with_signup_payment, o.accepted_on),
        else: []

    from_records(built, o.waivers, o.adjustments, &(&1.leg == leg))
  end

  defp from_records(schedule, waivers, adjustments, mine?) do
    waived =
      waivers |> Enum.filter(&(is_nil(&1.withdrawn_on) and mine?.(&1))) |> Enum.map(& &1.amount)

    adjusted = adjustments |> Enum.filter(mine?) |> Enum.map(& &1.amount)
    raised = adjusted |> Enum.filter(&(&1 > 0)) |> Enum.sum()
    lowered = adjusted |> Enum.filter(&(&1 < 0)) |> Enum.sum()

    schedule
    |> Schedule.raise(raised)
    |> Schedule.reduce(Enum.sum(waived) - lowered)
  end

  @doc """
  due now(O): the scheduled amounts due on or before `today`, minus applied(O), not below zero.

  An amount is due **on** its due date (owner decision, 8 Dec, Q3); `today` is the UTC date
  (owner decision, 8 Dec). For a cancelled obligation, scheduled amounts due after the day it was
  cancelled never fall due (§3, and owner decision Q4).
  """
  def due_now(ledger, %ContributionObligation{} = o, %Date{} = today) do
    due_by(schedule(ledger, o), o, today) |> Kernel.-(applied(ledger, o)) |> max(0)
  end

  @doc """
  due now(O, L) for one leg of a split, from the leg's schedule (`schedule/3`) and the leg's
  applied amount. Used for what a leg of a cancelled split still accepts (owner decision, 8 Dec).
  """
  def due_now(ledger, %ContributionObligation{} = o, nil, %Date{} = today),
    do: due_now(ledger, o, today)

  def due_now(ledger, %ContributionObligation{} = o, leg, %Date{} = today) do
    planted :p8_leg_due_from_whole_obligation do
      due_now(ledger, o, today)
    else
      due_by(schedule(ledger, o, leg), o, today) |> Kernel.-(applied(ledger, o, leg)) |> max(0)
    end
  end

  defp due_by(schedule, o, today) do
    schedule
    |> Enum.filter(&(Date.compare(&1.due, today) != :gt))
    |> Enum.reject(&(o.cancelled_on && Date.compare(&1.due, o.cancelled_on) == :gt))
    |> Enum.map(& &1.amount)
    |> Enum.sum()
  end

  @doc "Overdue is a flag, not a state: `open` and due now(O) > 0."
  def overdue?(ledger, o, today), do: state(ledger, o) == :open and due_now(ledger, o, today) > 0

  @doc "The schedule with how much applied money fills each amount, oldest first (P18)."
  def schedule_fill(ledger, o), do: Schedule.fill(schedule(ledger, o), applied(ledger, o))

  # --- collection level --------------------------------------------------------------------

  def obligations_of(ledger, cid),
    do: ledger.obligations |> Map.values() |> Enum.filter(&(&1.collection_id == cid))

  def unmatched(ledger, cid) do
    ledger.receipts
    |> Map.values()
    |> Enum.filter(&(&1.collection_id == cid and SettlementRecord.unmatched?(&1)))
  end

  def unmatched_total(ledger, cid),
    do: ledger |> unmatched(cid) |> Enum.map(& &1.amount) |> Enum.sum()

  @doc "Receipts held on a shared wallet, in no collection's totals until assigned (Q8)."
  def held(ledger, wallet_address) do
    ledger.receipts
    |> Map.values()
    |> Enum.filter(&(&1.collection_id == nil and &1.wallet_address == wallet_address))
  end

  def held_total(ledger, wallet_address),
    do: ledger |> held(wallet_address) |> Enum.map(& &1.amount) |> Enum.sum()

  @doc """
  progress(C) = sum over O of received(O) + unmatched receipts of C (§5): every distinct receipt
  counts, money beyond a pledge included, nothing capped (owner decision, 8 Dec). Pledges are not
  progress.
  """
  def progress(ledger, cid) do
    obligations = obligations_of(ledger, cid)

    planted :p12_pledges_as_progress do
      obligations
      |> Enum.filter(&(&1.state == :open))
      |> Enum.map(&owed(ledger, &1))
      |> Enum.sum()
      |> Kernel.+(unmatched_total(ledger, cid))
    else
      planted :p12_cap_progress_at_applied do
        obligations
        |> Enum.map(&applied(ledger, &1))
        |> Enum.sum()
        |> Kernel.+(unmatched_total(ledger, cid))
      else
        obligations
        |> Enum.map(&received(ledger, &1))
        |> Enum.sum()
        |> Kernel.+(unmatched_total(ledger, cid))
      end
    end
  end

  @doc "The collection's totals, each recomputed now (P16)."
  def collection(ledger, cid) do
    c = Map.fetch!(ledger.collections, cid)
    os = obligations_of(ledger, cid)
    sum = fn f -> os |> Enum.map(&f.(ledger, &1)) |> Enum.sum() end
    unmatched = unmatched_total(ledger, cid)
    progress = progress(ledger, cid)

    %{
      owed: sum.(&owed/2),
      received: sum.(&received/2) + unmatched,
      applied: sum.(&applied/2),
      outstanding: sum.(&outstanding/2),
      excess: sum.(&excess/2),
      unmatched: unmatched,
      progress: progress,
      target: c.target,
      target_reached: c.target != nil and progress >= c.target,
      paid: Enum.count(os, &(state(ledger, &1) == :paid)),
      state: c.state
    }
  end

  @doc "Obligations (and legs) with excess > 0, for the collector (P7)."
  def excess_report(ledger, cid) do
    for o <- obligations_of(ledger, cid),
        leg <- legs(ledger, o),
        e = excess(ledger, o, leg),
        e > 0,
        do: %{obligation_id: o.id, leg: leg, excess: e}
  end

  @doc """
  What any viewer (a guardian, the organiser, the collector) is shown for an obligation, computed
  at read time. The viewer does not change the numbers (P16).
  """
  def view(ledger, oid, _viewer) do
    o = Map.fetch!(ledger.obligations, oid)

    %{
      state: state(ledger, o),
      owed: owed(ledger, o),
      received: received(ledger, o),
      applied: applied(ledger, o),
      outstanding: outstanding(ledger, o),
      excess: excess(ledger, o),
      legs:
        Map.new(legs(ledger, o), fn leg ->
          {leg,
           %{
             owed: owed(ledger, o, leg),
             applied: applied(ledger, o, leg),
             outstanding: outstanding(ledger, o, leg)
           }}
        end)
    }
  end
end
