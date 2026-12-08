defmodule Orchestrator.Domain.Observation do
  @moduledoc """
  The adapter contract's observation (`notes/adapter-contract.md` §4), in the orchestrator's own
  types: what the provider reported about one receiving request at one moment. It is the only
  thing that moves an attempt or a receipt.

  `from_contract/1` converts the contract's JSON shape (string keys, amounts as decimal strings)
  without loss of anything the money rules read.
  """

  defstruct [
    :url,
    :status,
    :observed_at,
    :wallet_address,
    :attempt_id,
    :incoming,
    :received,
    :asset,
    :completed,
    :completion,
    :expires_at,
    :created_at,
    :expiry_basis,
    :source
  ]

  @statuses %{
    "open" => :open,
    "receiving" => :receiving,
    "completed" => :completed,
    "expired" => :expired,
    "not_found" => :not_found
  }

  def from_contract(%{"url" => url, "status" => status} = m) do
    %__MODULE__{
      url: url,
      status: Map.fetch!(@statuses, status),
      observed_at: time(m["observedAt"]),
      wallet_address: m["walletAddress"],
      attempt_id: m["attemptId"],
      incoming: amount(m["incomingAmount"]),
      received: amount(m["receivedAmount"]),
      asset: asset(m["receivedAmount"] || m["incomingAmount"]),
      completed: m["completed"],
      completion: m["completion"],
      expires_at: time(m["expiresAt"]),
      created_at: time(m["createdAt"]),
      expiry_basis: m["expiryBasis"],
      source: m["source"]
    }
  end

  def from_contract(%__MODULE__{} = o), do: o

  defp amount(nil), do: nil
  defp amount(%{"value" => v}), do: String.to_integer(v)

  defp asset(%{"assetCode" => code, "assetScale" => scale}), do: %{code: code, scale: scale}
  defp asset(_), do: nil

  defp time(nil), do: nil

  defp time(s) do
    {:ok, dt, _} = DateTime.from_iso8601(s)
    dt
  end
end
