defmodule OrchestratorWeb.UITest do
  use ExUnit.Case, async: true

  import OrchestratorWeb.UI

  test "a payer's amount is shown in its own asset, not the collection's" do
    # What the payer's wallet reported in a cross-asset payment: XRP sent to a USD collection.
    sent = %{"value" => "50130312347", "assetCode" => "XRP", "assetScale" => 9}
    assert amount(sent) == "50.130312347 XRP"
  end

  test "an amount at its own scale, trailing zeros trimmed to two places" do
    assert amount(%{"value" => "45000000000", "assetCode" => "USD", "assetScale" => 9}) ==
             "45.00 USD"

    assert amount(%{"value" => "1234567", "assetCode" => "XRP", "assetScale" => 6}) ==
             "1.234567 XRP"

    assert amount(%{"value" => "250", "assetCode" => "USD", "assetScale" => 2}) == "2.50 USD"

    assert amount(%{"value" => "1500000", "assetCode" => "PTS", "assetScale" => 0}) ==
             "1,500,000 PTS"

    assert amount(%{"value" => "0", "assetCode" => "XRP", "assetScale" => 9}) == "0.00 XRP"
  end

  test "a quote's rate is the debit per unit received, at each side's scale" do
    xrp = fn v -> %{"value" => v, "assetCode" => "XRP", "assetScale" => 9} end
    usd = fn v, s -> %{"value" => v, "assetCode" => "USD", "assetScale" => s} end

    # The cross-asset quote of the demo's D4, at balance.
    assert rate(%{
             "debitAmount" => xrp.("50509192259"),
             "receiveAmount" => usd.("25000000000", 9)
           }) ==
             "2.0204 XRP per USD"

    # Scales that differ: 2.5 XRP (scale 9) for 1.00 USD (scale 2).
    assert rate(%{"debitAmount" => xrp.("2500000000"), "receiveAmount" => usd.("100", 2)}) ==
             "2.5000 XRP per USD"

    assert rate(%{"debitAmount" => xrp.("1"), "receiveAmount" => usd.("0", 9)}) == nil
    assert rate(nil) == nil
  end

  test "an amount the wallet did not report" do
    assert amount(nil) == "—"
  end

  test "amount at scale 9 agrees with money" do
    for v <- [0, 1, 10_000_000_000, 1_234_567_890_123] do
      assert amount(%{"value" => Integer.to_string(v), "assetCode" => "USD", "assetScale" => 9}) ==
               money(v, "USD")
    end
  end
end
