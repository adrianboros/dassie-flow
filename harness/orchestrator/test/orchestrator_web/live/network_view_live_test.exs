defmodule OrchestratorWeb.NetworkViewLiveTest do
  @moduledoc """
  The network view's page in the harness: it serves the component from its own folder, hands a
  late-coming page everything recorded so far as the log's own lines, and pushes each new event
  to the page as it is written.
  """
  use OrchestratorWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Orchestrator.NetworkView

  setup do
    start_supervised!({NetworkView, run: "page test", poll_ms: 1_000_000})
    :ok
  end

  test "the component and its style are served from network-view/", %{conn: conn} do
    js = get(conn, "/network-view/network-view.js")
    assert response(js, 200) =~ "class NetworkModel"
    assert get(conn, "/network-view/network-view.css") |> response(200) =~ ".nv-line"
    assert get(conn, "/network-view/test/synthetic.jsonl") |> response(404)
  end

  test "the page loads the component and catches up from the log", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/view")
    assert html =~ ~s(id="nv-root")
    assert html =~ "/network-view/network-view.js"
    assert html =~ "/view/log.jsonl"
  end

  test "the log is the recorded events, one JSON object per line", %{conn: conn} do
    NetworkView.caption("a note")
    Process.sleep(50)
    body = get(conn, "/view/log.jsonl") |> response(200)
    events = body |> String.split("\n", trim: true) |> Enum.map(&Jason.decode!/1)
    assert [%{"kind" => "run.start", "seq" => 1}, %{"kind" => "topology"} | _] = events
    assert Enum.any?(events, &(&1["text"] == "a note" and &1["explains"] == true))
  end

  test "a new event is pushed to a connected page", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/view")
    NetworkView.emit("hops", "hop", "2026-12-14T10:00:00.000Z", %{"from" => "d8", "to" => "d5"})
    assert_push_event(view, "nv", %{"kind" => "hop", "from" => "d8", "src" => "hops"})
  end
end
