# snapshot of one obligation: attempts, receipts and the totals per leg (value of the file)
oid = System.get_env("SNAP_OID") || "o-d3-a"
l = Orchestrator.Flow.ledger()
alias Orchestrator.Domain.Totals
v = Totals.view(l, oid, :guardian)
atts =
  l.attempts |> Map.values() |> Enum.filter(&(&1.obligation_id == oid)) |> Enum.sort_by(& &1.created_at, DateTime)
  |> Enum.map(fn a ->
    r = (Map.get(l.receipts, a.url) || %{amount: 0}).amount
    %{id: a.id, leg: a.leg, state: a.state, requested: a.requested, received: r, expires: a.expires_at && DateTime.to_iso8601(a.expires_at), url: a.url && String.slice(a.url, -36, 36)}
  end)
%{oid: oid, state: v.state, owed: v.owed, applied: v.applied, outstanding: v.outstanding, legs: v.legs, attempts: atts, unmatched: l.receipts |> Map.values() |> Enum.count()}
