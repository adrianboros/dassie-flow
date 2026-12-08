defmodule Orchestrator.Domain.SettlementRecord do
  @moduledoc """
  A receipt (`notes/money-rules.md` §1, §4): what the receiving side reports for one incoming
  payment, identified by the incoming payment's URL. There is exactly one record per URL; its
  `amount` is the latest cumulative received amount read (a level, never an increment), and it
  never goes down.

  `attempt_id` is the attempt that created the incoming payment, or `nil` for an *unmatched*
  receipt: one on the collection's collector wallet that no attempt claims. An unmatched receipt
  counts in the collection's received total and fundraiser progress and applies to no obligation
  until the organiser matches it by hand (`matched_to`, a dated, reversible act).

  On a wallet shared by several collections an unmatched receipt is *held on the wallet*:
  `collection_id` is `nil` and it is in no collection's totals until the organiser assigns it to
  one (`assigned`, a dated, reversible act; owner decision, 8 Dec).
  """

  @enforce_keys [:url, :wallet_address, :collection_id, :amount]
  defstruct [
    :url,
    :wallet_address,
    :asset,
    :collection_id,
    :leg,
    :attempt_id,
    :amount,
    :first_seen_at,
    :last_read_at,
    :matched_to,
    :assigned,
    late: false
  ]

  def unmatched?(%__MODULE__{attempt_id: nil, matched_to: nil, collection_id: cid})
      when cid != nil,
      do: true

  def unmatched?(_), do: false
end
