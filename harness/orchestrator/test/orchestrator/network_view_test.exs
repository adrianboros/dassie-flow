defmodule Orchestrator.NetworkViewTest do
  @moduledoc """
  The network view's recorder: order is arrival order, each source keeps its own time, feed lines
  are tailed whole, a repeated report is a level and is not written twice, and the log it writes
  is what the screen and a replay read.
  """
  use ExUnit.Case, async: false

  alias Orchestrator.NetworkView

  setup do
    dir = Path.join(System.tmp_dir!(), "nv-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    log = Path.join(dir, "run.jsonl")
    feed = Path.join(dir, "feed.jsonl")
    File.write!(feed, "")

    {:ok, pid} =
      start_supervised({NetworkView, run: "test run", log: log, feed: [feed], poll_ms: 20})

    Phoenix.PubSub.subscribe(Orchestrator.PubSub, NetworkView.topic())
    {:ok, pid: pid, log: log, feed: feed}
  end

  defp wait(fun, tries \\ 100) do
    cond do
      fun.() -> :ok
      tries == 0 -> flunk("timed out")
      true -> Process.sleep(20) && wait(fun, tries - 1)
    end
  end

  test "starts with the run, the topology and an explanation", %{log: log} do
    wait(fn -> length(NetworkView.events()) >= 3 end)
    [a, b, c | _] = NetworkView.events()
    assert {a["kind"], a["seq"]} == {"run.start", 1}
    assert {b["kind"], b["src"]} == {"topology", "topology"}
    assert c["explains"] == true and c["src"] == "caption"
    assert File.read!(log) |> String.split("\n", trim: true) |> length() >= 3
    assert length(b["nodes"]) == 10
  end

  test "feed lines are written in the order read, each with its own source time", %{feed: feed} do
    File.write!(
      feed,
      ~s({"src":"hops","t":"2026-12-14T10:00:05.000Z","kind":"hop","from":"d8","to":"d5"}\n),
      [:append]
    )

    File.write!(
      feed,
      ~s({"src":"hub","t":"2026-12-14T10:00:01.000Z","kind":"hub.op","node":"d5"}\n),
      [:append]
    )

    wait(fn -> Enum.count(NetworkView.events(), &(&1["kind"] in ["hop", "hub.op"])) == 2 end)
    [hop, hub] = Enum.filter(NetworkView.events(), &(&1["kind"] in ["hop", "hub.op"]))
    # the hub fact has the earlier time of its own source and is still second: nothing reorders
    assert hop["seq"] < hub["seq"]
    assert hop["t"] > hub["t"]
    assert hop["src"] == "hops" and hub["src"] == "hub"
  end

  test "a half-written feed line waits for its end", %{feed: feed} do
    File.write!(feed, ~s({"src":"hops","t":null,"kind":"hop","from":"d8"), [:append])
    Process.sleep(80)
    refute Enum.any?(NetworkView.events(), &(&1["kind"] == "hop"))
    File.write!(feed, ~s(,"to":"d5"}\n), [:append])
    wait(fn -> Enum.any?(NetworkView.events(), &(&1["kind"] == "hop")) end)
  end

  test "a feed file that shrank is read again from its start", %{feed: feed} do
    line = fn from -> ~s({"src":"hops","t":null,"kind":"hop","from":"#{from}","to":"d5"}\n) end
    File.write!(feed, line.("d8") <> line.("d9"))
    wait(fn -> Enum.count(NetworkView.events(), &(&1["kind"] == "hop")) == 2 end)
    File.write!(feed, line.("d10"))
    wait(fn -> Enum.any?(NetworkView.events(), &(&1["from"] == "d10")) end)
  end

  test "adapter events become view events; a repeated observation is written once" do
    obs = %{
      "url" => "https://d6.localhost:26006/incoming-payments/1",
      "status" => "receiving",
      "walletAddress" => "https://d6.localhost:26006/pay/dsusd",
      "incomingAmount" => %{"value" => "20000000000", "assetCode" => "USD", "assetScale" => 9},
      "receivedAmount" => %{"value" => "5900000000", "assetCode" => "USD", "assetScale" => 9}
    }

    ev = %{
      "eventId" => "e-1",
      "event" => "receivingRequest.observed",
      "occurredAt" => "2026-12-14T10:00:00Z",
      "data" => %{"observation" => obs}
    }

    NetworkView.note_adapter_events([ev, %{ev | "eventId" => "e-2"}])
    wait(fn -> Enum.any?(NetworkView.events(), &(&1["kind"] == "incoming.observed")) end)
    Process.sleep(50)
    [o] = Enum.filter(NetworkView.events(), &(&1["kind"] == "incoming.observed"))
    assert o["src"] == "adapter" and o["node"] == "d6" and o["t"] == "2026-12-14T10:00:00Z"
    assert o["received"]["value"] == "5900000000"
  end

  test "the log file holds exactly the events the screen gets", %{log: log} do
    NetworkView.caption("hello")
    wait(fn -> Enum.any?(NetworkView.events(), &(&1["text"] == "hello")) end)
    GenServer.stop(NetworkView)
    lines = log |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&Jason.decode!/1)
    assert Enum.map(lines, & &1["seq"]) == Enum.to_list(1..length(lines))
    assert List.last(lines)["kind"] == "run.end"
  end

  test "without a recorder everything is a no-op" do
    stop_supervised(NetworkView)
    assert NetworkView.emit("hops", "hop", nil, %{}) == :ok
    assert NetworkView.events() == []
    assert NetworkView.note_totals() == :ok
  end
end
