defmodule Orchestrator.Domain.PaymentAttempt do
  @moduledoc """
  One try at paying some of an obligation (of one leg, in a split): one incoming payment created
  at the collector's wallet, watched until it ends (`notes/money-rules.md` §4).

  States: `:created`, `:open`, `:receiving` (active) and `:complete`, `:expired`, `:failed`
  (terminal; a terminal attempt never leaves its state).

  - `creation` records what the creation call answered: `:pending` (not answered yet), `:ok`,
    `:refused` or `:unknown` (the outcome is unknown and only a list can resolve it, P22).
  - `failure_permission` holds the payer-side signal (a denial, a lapse, an unrequested
    cancellation or a definite failure) that *permits*, never forces, ending an `open` attempt as
    `failed` (adapter contract §9).
  """

  @enforce_keys [:id, :obligation_id, :collection_id, :requested, :wallet_address]
  defstruct [
    :id,
    :obligation_id,
    :collection_id,
    :leg,
    :requested,
    :wallet_address,
    :expires_at,
    :created_at,
    :by,
    :url,
    :authorisation_id,
    :failure_permission,
    :ended_at,
    state: :created,
    creation: :pending,
    cancel_requested: false
  ]

  @active [:created, :open, :receiving]
  @terminal [:complete, :expired, :failed]

  def active_states, do: @active
  def terminal_states, do: @terminal
  def active?(%__MODULE__{state: s}), do: s in @active
  def terminal?(%__MODULE__{state: s}), do: s in @terminal
end
