defmodule OrchestratorWeb.ChainTest do
  @moduledoc """
  The chain scenario (S3, optional): the teacher's trip collection at d9 and the deposit she pays
  the school from the same wallet. Checked here: the ten-minute script's collection list is
  unchanged unless the chain is switched on; the chain's two collections seed and show on the home
  screen; one wallet is the collector of one and the payer of the other; and nothing ties the
  deposit's amount to what the trip collection received (owner decision, 15 Dec 2026: no link).
  Runs against the mock provider.
  """
  use OrchestratorWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Orchestrator.{Demo, Flow, Payments}
  alias Orchestrator.Domain.Totals
  alias Orchestrator.Provider.Mock

  @offset 21_000
  @four ["d1-direct", "trip", "d10-fundraiser", "d3-split"]

  defp demo_env(extra) do
    before = Application.get_env(:orchestrator, :demo)

    Application.put_env(
      :orchestrator,
      :demo,
      [offset: @offset, public_url: "http://localhost:4002", today: ~D[2026-12-12]] ++ extra
    )

    on_exit(fn ->
      if before,
        do: Application.put_env(:orchestrator, :demo, before),
        else: Application.delete_env(:orchestrator, :demo)
    end)
  end

  defp boot do
    ledger = Demo.install()

    wallets =
      for {_, w} <- Demo.set().by["wallets"], do: {w["address"], w["assetCode"], w["assetScale"]}

    mock =
      start_supervised!(
        {Mock,
         clock: DateTime.utc_now(),
         wallets: wallets,
         payer_wallets: Enum.map(wallets, &elem(&1, 0))}
      )

    start_supervised!(Flow.sessions_child())

    start_supervised!(
      {Orchestrator.Store, name: Demo.store(), ledger: ledger, provider: Mock.provider(mock)}
    )

    mock
  end

  defp pay_in_full(mock, oid) do
    at = DateTime.utc_now()

    {:ok, a} =
      Payments.start_attempt(Demo.store(), oid, at: at, expires_at: DateTime.add(at, 86_400))

    :ok = Mock.pay(mock, a.url, a.requested)
    {:ok, _} = Payments.reconcile_attempt(Demo.store(), a.id)
    a
  end

  test "without the chain switch the collections are the four of the ten-minute script" do
    demo_env([])
    assert Demo.collections() == @four
    demo_env(chain: false)
    assert Demo.collections() == @four
    demo_env(chain: true)
    assert Demo.collections() == @four ++ ["chain-trip", "chain-deposit"]
    demo_env(collections: ["chain-trip"], chain: true)
    assert Demo.collections() == ["chain-trip"]
  end

  test "the default seed holds none of the chain's collections" do
    demo_env([])
    boot()
    assert Flow.ledger().collections |> Map.keys() |> Enum.sort() == Enum.sort(@four)
  end

  describe "with the chain on" do
    setup do
      demo_env(chain: true)
      %{mock: boot()}
    end

    test "both collections are on the home screen with their own totals", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/")
      assert html =~ "Trip money, collected by the teacher"
      assert html =~ "Trip deposit, class of Tomas"
      assert html =~ "50.00 USD"
    end

    test "one wallet collects the trip and pays the deposit; each receipt counts on its own side",
         %{mock: mock} do
      l = Flow.ledger()
      trip_wallet = l.collections["chain-trip"].collector.wallet_address
      assert trip_wallet =~ "/pay/dsusd"
      assert Demo.payer_wallet("o-chain-deposit") == trip_wallet

      pay_in_full(mock, "o-chain-p1")

      l = Flow.ledger()
      assert Totals.collection(l, "chain-trip").received == 25_000_000_000
      assert Totals.collection(l, "chain-deposit").received == 0
    end

    test "the deposit's amount is typed: the app does not compare it with what was collected",
         %{mock: mock} do
      pay_in_full(mock, "o-chain-p1")
      d = pay_in_full(mock, "o-chain-deposit")
      assert d.requested == 50_000_000_000

      l = Flow.ledger()
      # 25 collected, 50 forwarded: nothing notices, each collection is consistent by itself.
      assert Totals.collection(l, "chain-trip").received == 25_000_000_000
      assert Totals.collection(l, "chain-deposit").received == 50_000_000_000
      assert Totals.collection(l, "chain-deposit").outstanding == 0
    end
  end
end
