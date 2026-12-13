defmodule OrchestratorWeb.PayerLegsTest do
  @moduledoc """
  The split screens (S5.2): the leg picker, a payment for one leg, the leg kept on the way back
  from the wallet, the payer mode kept beside the leg, and the organiser's row while a leg is
  being paid. The seeded demo runs against the mock provider in place of the Open Payments
  adapter; `d3-split`'s obligation `o-d3-a` owes 25.00 XRP to the school and 5.00 to the gift leg.
  """
  use OrchestratorWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Orchestrator.{Demo, Flow, Store}
  alias Orchestrator.Provider.Mock

  @offset 21_000

  setup do
    before = Application.get_env(:orchestrator, :demo)

    Application.put_env(:orchestrator, :demo,
      offset: @offset,
      public_url: "http://localhost:4002",
      today: ~D[2026-12-12]
    )

    on_exit(fn ->
      if before,
        do: Application.put_env(:orchestrator, :demo, before),
        else: Application.delete_env(:orchestrator, :demo)
    end)

    ledger = Demo.install()

    wallets =
      for {_, w} <- Demo.set().by["wallets"], do: {w["address"], w["assetCode"], w["assetScale"]}

    core = "https://d5.localhost:#{5005 + @offset}/pay/xrp"

    mock =
      start_supervised!(
        {Mock,
         clock: DateTime.utc_now(),
         wallets: wallets,
         payer_wallets: [core | Enum.map(wallets, &elem(&1, 0))]}
      )

    start_supervised!(Flow.sessions_child())

    start_supervised!(
      {Orchestrator.Store, name: Demo.store(), ledger: ledger, provider: Mock.provider(mock)}
    )

    %{mock: mock}
  end

  defp active(oid, leg), do: Flow.active_attempt(Flow.ledger(), oid, leg)

  defp authorisations(mock),
    do: Enum.count(Mock.messages(mock), &(&1["operation"] == "authorisePayment"))

  test "a split without a leg shows the picker and no pay button", %{conn: conn} do
    {:ok, view, html} = live(conn, "/pay/o-d3-a")

    assert has_element?(view, "#leg-school")
    assert has_element?(view, "#leg-gift")
    refute has_element?(view, "#pay")
    assert html =~ "Pay the school part"
    assert html =~ "Pay the gift part"
  end

  test "a leg is paid on its own: its amount, its attempt, the other leg still free", %{
    conn: conn
  } do
    {:ok, view, html} = live(conn, "/pay/o-d3-a?leg=school")
    assert view |> element("#pay") |> render() =~ "Review and pay 25.00 XRP"
    # The line shows the leg's share, not the whole line (S5.2's Q17).
    assert html =~ "the school part of 30.00 XRP"
    refute html =~ ~r{<span>\s*30\.00 XRP\s*</span>}

    view |> element("#pay") |> render_click()

    school = active("o-d3-a", "school")
    assert school.leg == "school"
    assert school.requested == 25_000_000_000
    assert active("o-d3-a", "gift") == nil
    assert active("o-d3-a", nil) == nil

    # The gift leg can be started while the school leg is in progress (money rules §5).
    {:ok, gift_view, _} = live(conn, "/pay/o-d3-a?leg=gift")
    assert gift_view |> element("#pay") |> render() =~ "Review and pay 5.00 XRP"
    gift_view |> element("#pay") |> render_click()
    assert active("o-d3-a", "gift").requested == 5_000_000_000
    assert active("o-d3-a", "school").id == school.id
  end

  test "a leg the obligation does not have does not fail the page", %{conn: conn} do
    {:ok, view, _} = live(conn, "/pay/o-d3-a?leg=nope")
    assert has_element?(view, "#leg-school")
    refute has_element?(view, "#pay")

    # A leg on an obligation that is not split is ignored: the whole amount is offered.
    {:ok, view, _} = live(conn, "/pay/o-d1-direct?leg=gift")
    assert view |> element("#pay") |> render() =~ "Review and pay 10.00 XRP"
  end

  test "switching the payer mode keeps the leg, and picking a leg keeps the mode", %{conn: conn} do
    {:ok, view, _} = live(conn, "/pay/o-d3-a?leg=school")

    assert view |> element("#mode-core") |> render() =~
             ~s(href="/pay/o-d3-a?leg=school&amp;payer=core")

    assert view |> element("#leg-gift a") |> render() =~ ~s(href="/pay/o-d3-a?leg=gift")

    {:ok, view, _} = live(conn, "/pay/o-d3-a?leg=school&payer=core")
    assert view |> element("#mode-parent") |> render() =~ ~s(href="/pay/o-d3-a?leg=school")

    assert view |> element("#leg-gift a") |> render() =~
             ~s(href="/pay/o-d3-a?leg=gift&amp;payer=core")
  end

  test "the way back from the wallet keeps the leg and the payer mode", %{conn: conn} do
    {:ok, view, _} = live(conn, "/pay/o-d3-a?leg=gift&payer=core")
    view |> element("#pay") |> render_click()
    auth = active("o-d3-a", "gift").authorisation_id
    assert auth

    # The mock continues the grant without an interaction reference; whatever the result, the
    # browser comes back to the leg it left, in the mode it left.
    to = conn |> get("/finish?authorisation=#{auth}") |> redirected_to()
    uri = URI.parse(to)
    assert uri.path == "/pay/o-d3-a"

    assert %{"returned" => r, "leg" => "gift", "payer" => "core"} = URI.decode_query(uri.query)
    assert r in ["ok", "error"]
  end

  test "the organiser's row shows a leg's payment in progress", %{conn: conn} do
    {:ok, payer, _} = live(conn, "/pay/o-d3-a?leg=gift")
    payer |> element("#pay") |> render_click()

    {:ok, view, _} = live(conn, "/organiser/d3-split")
    row = view |> element("#row-o-d3-a .flow-row", "d3-fam-a") |> render()
    assert row =~ "payment started"
    assert view |> element("#row-o-d3-a-gift") |> render() =~ "5.00 XRP still due"
    assert view |> element("#row-o-d3-a-school") |> render() =~ "25.00 XRP still due"
  end

  test "asking again is refused once the attempt's request has what it asked for", %{
    conn: conn,
    mock: mock
  } do
    {:ok, view, _} = live(conn, "/pay/o-d3-a?leg=school")
    view |> element("#pay") |> render_click()
    a = active("o-d3-a", "school")
    asked = authorisations(mock)

    # The money arrives on the collector's side while the screen still shows the attempt.
    :ok = Mock.pay(mock, a.url, 25_000_000_000)
    render_click(view, "ask_again", %{})

    assert authorisations(mock) == asked
    assert Store.read(Demo.store(), & &1.attempts[a.id].state) == :complete
    assert render(view) =~ "paid"
  end
end
