defmodule Orchestrator.NetworkView do
  @moduledoc """
  The event recorder of the network view (`notes/network-view-events.md`).

  One process writes the log: every event gets the next `seq`, the time it was received (`rec`),
  and keeps its own source's time (`t`). It is appended to a JSON-lines file (when `:log` is set),
  kept in memory for the screen, and broadcast on `Orchestrator.PubSub`, topic `"network_view"`,
  as `{:nv_event, event}`. Events never change order after they are written.

  Three streams meet here, each with its own time and none reordered to suit another:

  - what the harness itself reports: the adapter's events (`note_adapter_events/1`), the quote
    (`note_quote/3`) and the collection totals it holds (`note_totals/0`);
  - lines of the **feed**, a JSON-lines file another program appends to (the hop follower and the
    settlement and XRP Ledger recorders of `harness/network-view-feed/`), tailed here;
  - the run's own start and end, and the captions.

  Every function here is a no-op while the recorder is not running, so the harness without a demo
  network (and its tests) is unchanged.
  """
  use GenServer

  alias Orchestrator.{Demo, Flow, Store}
  alias Orchestrator.Domain.Totals

  @name __MODULE__
  @topic "network_view"
  @poll_ms 200

  def topic, do: @topic
  def running?, do: Process.whereis(@name) != nil

  def child_spec(opts), do: %{id: @name, start: {__MODULE__, :start_link, [opts]}}
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: @name)

  @doc "Appends one event from `src` with that source's own time `t` (a `DateTime`, an ISO string, or nil)."
  def emit(src, kind, t, fields) when is_map(fields) do
    if running?(), do: GenServer.cast(@name, {:emit, src, kind, t, fields}), else: :ok
  end

  @doc "Every event written so far, oldest first."
  def events, do: if(running?(), do: GenServer.call(@name, :events), else: [])

  @doc "Ends the run: writes `run.end`."
  def finish(reason \\ nil),
    do: emit("recorder", "run.end", DateTime.utc_now(), %{"reason" => reason})

  @doc "A caption: an explanation by the demo's author, shown apart from what was observed."
  def caption(text), do: emit("caption", "caption", nil, %{"text" => text, "explains" => true})

  # --- what the harness reports ---------------------------------------------------------------

  @doc "The adapter's events as the view's events (called with the events the adapter just drained)."
  def note_adapter_events(events) do
    if running?(), do: Enum.each(events, &adapter_event/1)
    :ok
  end

  @doc "A quote the payer's wallet gave for an attempt (the result of the adapter's `authorisePayment`)."
  def note_quote(aid, input, %{"quote" => %{"debitAmount" => debit, "receiveAmount" => receive}}) do
    emit("adapter", "quote", DateTime.utc_now(), %{
      "attempt" => aid,
      "payer" => node_of(input["payerWalletAddress"]),
      "receiver" => node_of(input["receivingRequestUrl"]),
      "debit" => debit,
      "receive" => receive
    })
  end

  def note_quote(_aid, _input, _out), do: :ok

  @doc "The totals the harness holds for each seeded collection, written for those that changed."
  def note_totals do
    if running?() and Demo.enabled?() do
      l = Store.ledger(Demo.store())

      for cid <- Demo.collections(), c = l.collections[cid], c != nil do
        t = Totals.collection(l, cid)
        asset = %{"assetCode" => c.asset.code, "assetScale" => c.asset.scale}

        emit("harness", "totals", DateTime.utc_now(), %{
          "collection" => cid,
          "progress" => Map.put(asset, "value", Integer.to_string(t.progress)),
          "target" => c.target && Map.put(asset, "value", Integer.to_string(c.target))
        })
      end
    end

    :ok
  end

  @doc """
  What the adapter reported about one incoming payment (an observation: a result of a read, a list
  or a close, or an observed event). Written with the observation's own `observedAt`; a report that
  repeats the last one for the same payment is not written again.
  """
  def note_observation(o, at \\ nil, event_id \\ nil)

  def note_observation(%{"walletAddress" => wallet} = o, at, event_id) do
    emit("adapter", "incoming.observed", at || o["observedAt"], %{
      "node" => node_of(wallet),
      "url" => o["url"],
      "status" => o["status"],
      "received" => o["receivedAmount"],
      "incoming" => o["incomingAmount"],
      "adapterEvent" => event_id
    })
  end

  def note_observation(_, _, _), do: :ok

  defp adapter_event(
         %{"event" => "receivingRequest.observed", "data" => %{"observation" => o}} = e
       ),
       do: note_observation(o, e["occurredAt"], e["eventId"])

  defp adapter_event(%{"event" => "payer.paymentChanged", "data" => d} = e) do
    out = d["outgoingPayment"] || %{}

    emit("adapter", "payment.status", e["occurredAt"], %{
      "attempt" => d["attemptId"],
      "payer" => payer_node(d["attemptId"]),
      "state" => out["state"],
      "sent" => out["sentAmount"],
      "receive" => out["receiveAmount"],
      "adapterEvent" => e["eventId"]
    })
  end

  defp adapter_event(%{"event" => "payer.consentRequired", "data" => d} = e) do
    emit("adapter", "consent", e["occurredAt"], %{
      "attempt" => d["attemptId"],
      "payer" => payer_node(d["attemptId"]),
      "adapterEvent" => e["eventId"]
    })
  end

  defp adapter_event(_), do: :ok

  defp payer_node(aid) do
    case Flow.session(aid)[:payer] do
      nil ->
        with oid when is_binary(oid) <- obligation_of(aid), do: node_of(Demo.payer_wallet(oid))

      address ->
        node_of(address)
    end
  rescue
    _ -> nil
  end

  defp obligation_of(aid),
    do: Store.read(Demo.store(), fn l -> l.attempts[aid] && l.attempts[aid].obligation_id end)

  @doc "The demo node (`d5`…) a wallet address or incoming-payment URL belongs to, or nil."
  def node_of(nil), do: nil

  def node_of(address) do
    case Regex.run(~r{//d(\d+)\.localhost}, address) do
      [_, n] -> "d" <> n
      nil -> if Demo.enabled?(), do: wallet_node(address), else: nil
    end
  end

  defp wallet_node(address) do
    with %{node: node} <- Demo.wallet_page(address), do: node
  rescue
    _ -> nil
  end

  # --- the topology (source: notes/demo-network.md) --------------------------------------------

  @doc "The topology event's fields: the nodes and lines of the demo network."
  def topology do
    %{
      "nodes" => [
        node("d8", "Parent 1", "d8 · pays DSUSD", "periphery"),
        node("d9", "Parent 2", "d9 · pays DSUSD", "periphery"),
        node("d10", "Parent 3", "d10 · pays XRP", "periphery"),
        node("fd", "Front door", "names the parents", "door"),
        node("d5", "Kidgarten node", "d5 · converts", "core"),
        node("d6", "School", "d6 · receives DSUSD", "core"),
        node("d7", "Association", "d7 · receives XRP", "core"),
        node("hubD", "DSUSD hub", "4 validators", "hub"),
        node("hubX", "XRP hub", "4 validators", "hub"),
        node("xrpl", "XRP Ledger", "dev ledger (fake)", "ledger")
      ],
      "links" =>
        Enum.map(~w(d8 d9 d10 d6 d7), &link("d5", &1, "peer")) ++
          Enum.map(~w(d8 d9 d10), &link(&1, "fd", "relay")) ++
          [
            link("d5", "hubX", "settles"),
            link("d5", "hubD", "settles"),
            link("d6", "hubD", "settles"),
            link("d7", "hubX", "settles"),
            link("hubX", "xrpl", "ledger"),
            link("hubD", "xrpl", "ledger")
          ]
    }
  end

  defp node(id, label, sub, role),
    do: %{"id" => id, "label" => label, "sub" => sub, "role" => role}

  defp link(a, b, kind), do: %{"a" => a, "b" => b, "kind" => kind}

  # --- the process -------------------------------------------------------------------------------

  @impl true
  def init(opts) do
    Process.flag(:trap_exit, true)
    log = Keyword.get(opts, :log)
    if log, do: File.mkdir_p!(Path.dirname(log))
    file = log && File.open!(log, [:append, :utf8])

    state = %{
      seq: 0,
      file: file,
      events: [],
      feeds: Map.new(Keyword.get(opts, :feed, []), &{&1, 0}),
      last: %{},
      poll: Keyword.get(opts, :poll_ms, @poll_ms)
    }

    state =
      state
      |> write("recorder", "run.start", DateTime.utc_now(), %{
        "run" => Keyword.get(opts, :run, "demo run"),
        "scenario" => "kidgarten-demo"
      })
      |> write("topology", "topology", nil, topology())
      |> write("caption", "caption", nil, %{
        "text" =>
          "Lines are the demo network's peerings. A line lights only when the hop feed reports a packet between its two nodes.",
        "explains" => true
      })

    schedule(state)
    {:ok, state}
  end

  @impl true
  def handle_call(:events, _from, s), do: {:reply, Enum.reverse(s.events), s}

  @impl true
  def handle_cast({:emit, src, kind, t, fields}, s),
    do: {:noreply, maybe_write(s, src, kind, t, fields)}

  @impl true
  def handle_info(:poll, s) do
    s = Enum.reduce(Map.keys(s.feeds), s, &read_feed(&2, &1))
    schedule(s)
    {:noreply, s}
  end

  @impl true
  def terminate(_reason, s) do
    # A stopped harness ends its run in the log; a log that stops without this was cut off.
    s = write(s, "recorder", "run.end", DateTime.utc_now(), %{"reason" => "harness stopped"})
    s.file && File.close(s.file)
  end

  defp schedule(s), do: Process.send_after(self(), :poll, s.poll)

  # A report that says again what the last one for the same thing said is a level, not an event
  # (adapter contract §4): it is not written a second time.
  defp maybe_write(s, src, kind, t, fields) do
    key = dedupe_key(kind, fields)

    cond do
      key == nil -> write(s, src, kind, t, fields)
      s.last[key] == dedupe_value(fields) -> s
      true -> write(%{s | last: Map.put(s.last, key, dedupe_value(fields))}, src, kind, t, fields)
    end
  end

  defp dedupe_key("incoming.observed", f), do: {:incoming, f["url"]}
  defp dedupe_key("payment.status", f), do: {:payment, f["attempt"]}
  defp dedupe_key("totals", f), do: {:totals, f["collection"]}
  defp dedupe_key(_, _), do: nil

  defp dedupe_value(f), do: Map.drop(f, ["adapterEvent"])

  defp write(s, src, kind, t, fields) do
    seq = s.seq + 1

    event =
      Map.merge(fields, %{
        "v" => 1,
        "seq" => seq,
        "rec" => iso(DateTime.utc_now()),
        "src" => src,
        "t" => iso(t),
        "kind" => kind
      })

    if s.file, do: IO.write(s.file, [Jason.encode!(event), "\n"])
    Phoenix.PubSub.broadcast(Orchestrator.PubSub, @topic, {:nv_event, event})
    %{s | seq: seq, events: [event | s.events]}
  end

  defp iso(nil), do: nil
  defp iso(%DateTime{} = t), do: t |> DateTime.truncate(:millisecond) |> DateTime.to_iso8601()
  defp iso(t) when is_binary(t), do: t

  # --- the feed ----------------------------------------------------------------------------------

  # Reads the complete lines appended since the last poll. A line is the feed's own:
  # `{"src": …, "t": …, "kind": …, …}`; the recorder adds the envelope.
  # A feed file that shrank was truncated or replaced: it is read again from its start. A feed file
  # is read from its start, so each run is given a new one (harness/network-view-feed/README.md).
  defp read_feed(s, path) do
    s =
      case File.stat(path) do
        {:ok, %{size: size}} when size < :erlang.map_get(path, s.feeds) ->
          %{s | feeds: Map.put(s.feeds, path, 0)}

        _ ->
          s
      end

    with {:ok, %{size: size}} <- File.stat(path),
         pos when size > pos <- s.feeds[path],
         {:ok, data} <- read_range(path, pos, size - pos) do
      {complete, _partial} = split_complete(data)
      s = %{s | feeds: Map.put(s.feeds, path, pos + byte_size(complete))}

      complete
      |> String.split("\n", trim: true)
      |> Enum.reduce(s, fn line, s ->
        case Jason.decode(line) do
          {:ok, %{"src" => src, "kind" => kind} = f} ->
            maybe_write(
              s,
              src,
              kind,
              f["t"],
              Map.drop(f, ["src", "kind", "t", "v", "seq", "rec"])
            )

          _ ->
            s
        end
      end)
    else
      _ -> s
    end
  end

  defp read_range(path, pos, len) do
    File.open(path, [:read, :binary], fn f ->
      {:ok, _} = :file.position(f, pos)
      IO.binread(f, len)
    end)
    |> case do
      {:ok, data} when is_binary(data) -> {:ok, data}
      _ -> :error
    end
  end

  defp split_complete(data) do
    case :binary.matches(data, "\n") do
      [] ->
        {"", data}

      ms ->
        {at, _} = List.last(ms)
        {binary_part(data, 0, at + 1), binary_part(data, at + 1, byte_size(data) - at - 1)}
    end
  end
end
