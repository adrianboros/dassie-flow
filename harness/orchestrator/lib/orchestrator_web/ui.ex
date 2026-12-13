defmodule OrchestratorWeb.UI do
  @moduledoc """
  What the screens share: amount formatting and the one visual style (`assets/css/app.css`,
  classes `flow-*`). Phone width first: one column, large touch targets, nothing hidden behind
  hover.
  """
  use Phoenix.Component

  @doc "An integer amount at scale 9 as text: `45000000000` USD → `45.00 USD`; trailing zeros trimmed to two places."
  def money(nil, _code), do: "—"

  def money(value, code) when is_integer(value) do
    whole = div(value, 1_000_000_000)
    frac = value |> rem(1_000_000_000) |> Integer.to_string() |> String.pad_leading(9, "0")
    frac = frac |> String.trim_trailing("0") |> String.pad_trailing(2, "0")
    "#{group(whole)}.#{frac} #{code}"
  end

  @doc """
  An Open Payments amount in its own asset, at its own scale: `%{"value" => "50130312347",
  "assetCode" => "XRP", "assetScale" => 9}` → `50.130312347 XRP`. For what a payer's wallet reports,
  which is in the payer's asset, not the collection's.
  """
  def amount(nil), do: "—"

  def amount(%{"value" => v, "assetCode" => code, "assetScale" => scale})
      when is_binary(v) and is_integer(scale) and scale >= 0 do
    value = String.to_integer(v)
    unit = Integer.pow(10, scale)
    whole = div(value, unit)

    frac =
      if scale == 0,
        do: "",
        else:
          value
          |> rem(unit)
          |> Integer.to_string()
          |> String.pad_leading(scale, "0")
          |> String.trim_trailing("0")
          |> String.pad_trailing(min(2, scale), "0")

    if frac == "", do: "#{group(whole)} #{code}", else: "#{group(whole)}.#{frac} #{code}"
  end

  @doc """
  A quote's rate, the debit per unit received, to four places: `50509192259` XRP for
  `25000000000` USD (both scale 9) → `2.0204 XRP per USD`. `nil` for a quote that receives
  nothing.
  """
  def rate(%{"debitAmount" => d, "receiveAmount" => r}) do
    dv = String.to_integer(d["value"])
    rv = String.to_integer(r["value"])

    if rv == 0 do
      nil
    else
      num = dv * Integer.pow(10, r["assetScale"]) * 10_000
      den = rv * Integer.pow(10, d["assetScale"])
      q = div(num + div(den, 2), den)
      frac = q |> rem(10_000) |> Integer.to_string() |> String.pad_leading(4, "0")
      "#{group(div(q, 10_000))}.#{frac} #{d["assetCode"]} per #{r["assetCode"]}"
    end
  end

  def rate(_), do: nil

  defp group(n), do: n |> Integer.to_string() |> String.replace(~r/(\d)(?=(\d{3})+$)/, "\\1,")

  attr :tone, :atom, default: :neutral
  slot :inner_block, required: true

  def chip(assigns) do
    ~H"""
    <span class={"flow-chip flow-chip-#{@tone}"}>{render_slot(@inner_block)}</span>
    """
  end

  attr :label, :string, required: true
  attr :value, :string, required: true

  def stat(assigns) do
    ~H"""
    <div class="flow-stat">
      <div class="flow-stat-value">{@value}</div>
      <div class="flow-stat-label">{@label}</div>
    </div>
    """
  end

  @doc "Where a collection's money goes: its collector's host, or each leg's host in a split."
  def collectors(%{legs: legs}) when is_list(legs),
    do: Enum.map_join(legs, " and ", &"#{&1.id} at #{host_of(&1.collector.wallet_address)}")

  def collectors(%{collector: c}), do: host_of(c.wallet_address)

  def host_of(url),
    do:
      url |> URI.parse() |> then(&"#{&1.host}#{if &1.port not in [nil, 443], do: ":#{&1.port}"}")
end
