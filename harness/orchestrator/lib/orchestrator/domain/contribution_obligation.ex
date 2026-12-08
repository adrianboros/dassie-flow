defmodule Orchestrator.Domain.ContributionObligation do
  @moduledoc """
  What one family owes in one collection (`notes/money-rules.md` §1, §3): lines, a schedule of
  scheduled amounts with due dates, waivers and dated adjustments.

  The stored `state` is one of `:draft`, `:open` or `:cancelled`. `paid` is never stored: it is
  computed from the numbers (`Orchestrator.Domain.Totals.state/2`), so `open ⇄ paid` follows the
  receipts and waivers.

  - A line is `%{id, label, amount, participant, shares}`; `shares` is `nil` outside a split and a
    map `leg id => amount` in one.
  - A waiver is `%{id, amount, on, leg, withdrawn_on}`; it reduces what is owed and is never a
    receipt.
  - An adjustment is `%{id, amount, on, leg, line_id, note}`, a signed, dated correction recorded
    after issue instead of editing a line (P17).
  - A scheduled amount is `%{due, amount}`.
  """

  @enforce_keys [:id, :collection_id]
  defstruct [
    :id,
    :collection_id,
    :family_id,
    :schedule_option,
    :issued_on,
    :accepted_on,
    :cancelled_on,
    state: :draft,
    lines: [],
    schedule: [],
    waivers: [],
    adjustments: []
  ]

  @doc "A line's amount for a leg (`nil` is the whole line outside a split)."
  def line_amount(%{shares: nil, amount: amount}, nil), do: amount
  def line_amount(%{shares: shares}, leg) when is_map(shares), do: Map.get(shares, leg, 0)
  def line_amount(_, _), do: 0

  def active_waivers(%__MODULE__{waivers: ws}), do: Enum.filter(ws, &is_nil(&1.withdrawn_on))
end
