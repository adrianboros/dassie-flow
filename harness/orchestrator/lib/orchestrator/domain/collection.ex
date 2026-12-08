defmodule Orchestrator.Domain.Collection do
  @moduledoc """
  A collection: one purpose, one collector (or, for a split, one collector per leg), one asset and
  a set of obligations (`notes/money-rules.md` §1, §2, §5).

  States: `:draft → :open → :closed`. There is no reopen. Once open, the collector wallet
  address(es), the asset and the schedule options are fixed (P14): the wallet addresses are
  snapshotted in `opened_wallets` when the collection opens and every attempt is created on them.

  A collector is a map `%{id, kind, wallet_address}`, with `asset` (`%{code, scale}`) when its
  wallet's asset is known; a leg is `%{id, collector}`. A split's legs share the collection's
  asset (owner decision, 8 Dec). A collection
  that is not a split has one implicit leg whose id is `nil`.
  """

  @enforce_keys [:id, :kind, :asset]
  defstruct [
    :id,
    :purpose,
    :kind,
    :organiser,
    :collector,
    :asset,
    :due_date,
    :target,
    :opened_at,
    :closed_at,
    state: :draft,
    legs: nil,
    starts_with_signup_payment: false,
    schedule_options: [],
    opened_wallets: nil,
    capabilities: %{}
  ]

  @type leg_id :: String.t() | nil

  @doc "The leg ids of the collection: `[nil]` unless it is a split."
  def leg_ids(%__MODULE__{legs: nil}), do: [nil]
  def leg_ids(%__MODULE__{legs: legs}), do: Enum.map(legs, & &1.id)

  def split?(%__MODULE__{legs: legs}), do: legs != nil

  @doc "The collector of a leg as currently set (before opening it may still change)."
  def collector(%__MODULE__{legs: nil, collector: c}, nil), do: c

  def collector(%__MODULE__{legs: legs}, leg) when is_list(legs) do
    case Enum.find(legs, &(&1.id == leg)) do
      nil -> nil
      l -> l.collector
    end
  end

  def collector(_, _), do: nil

  @doc "The collector wallet addresses as currently set, by leg."
  def current_wallets(%__MODULE__{} = c) do
    Map.new(leg_ids(c), fn leg -> {leg, collector(c, leg) && collector(c, leg).wallet_address} end)
  end

  @doc """
  The wallet address of record for a leg: the one snapshotted when the collection opened. A draft
  collection has none (no attempt can be created on a draft collection).
  """
  def wallet_of_record(%__MODULE__{state: :draft}, _leg), do: nil
  def wallet_of_record(%__MODULE__{opened_wallets: w}, leg), do: Map.get(w || %{}, leg)

  @doc "Every wallet address of record of the collection."
  def wallets_of_record(%__MODULE__{state: :draft}), do: []
  def wallets_of_record(%__MODULE__{opened_wallets: w}), do: Map.values(w || %{})

  @doc "The leg whose wallet of record is `address`, or `:none`."
  def leg_for_wallet(%__MODULE__{} = c, address) do
    case Enum.find(c.opened_wallets || %{}, fn {_leg, w} -> w == address end) do
      nil -> :none
      {leg, _} -> leg
    end
  end
end
