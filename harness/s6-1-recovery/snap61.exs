l = Orchestrator.Flow.ledger()
t = Orchestrator.Domain.Totals.collection(l, "trip") |> Map.take([:owed, :received, :applied, :outstanding, :progress])
obl = for o <- ~w(o-trip-f01 o-trip-f02 o-trip-f03), do: (v = Orchestrator.Domain.Totals.view(l, o, :guardian); %{o: o, state: v.state, applied: v.applied, outstanding: v.outstanding})
atts = l.attempts |> Map.values() |> Enum.map(&%{id: &1.id, o: &1.obligation_id, state: &1.state, url: &1.url && String.slice(&1.url, -36, 36)})
rcpts = l.receipts |> Map.values() |> Enum.map(&%{url: String.slice(&1.url, -36, 36), amount: &1.amount, attempt: &1.attempt_id, matched: &1.matched_to})
%{at: DateTime.utc_now(), trip: t, obligations: obl, attempts: atts, receipts: rcpts}
