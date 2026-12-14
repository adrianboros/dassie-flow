defmodule OrchestratorWeb.NetworkViewLive do
  @moduledoc """
  The network view (S5.6) embedded in the harness: a wide page that stands beside the iOS
  Simulator. The component itself is `network-view/` (no Elixir in it); this page loads it,
  catches up from `/view/log.jsonl` (everything recorded so far) and then receives each new event
  as it is written (`Orchestrator.NetworkView`). The page draws nothing the log does not hold.
  """
  use OrchestratorWeb, :live_view

  alias Orchestrator.NetworkView

  def mount(_params, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(Orchestrator.PubSub, NetworkView.topic())
    {:ok, assign(socket, page_title: "Network view")}
  end

  def handle_info({:nv_event, event}, socket), do: {:noreply, push_event(socket, "nv", event)}

  def render(assigns) do
    ~H"""
    <link rel="stylesheet" href="/network-view/network-view.css" />
    <div id="nv-root" phx-update="ignore"></div>
    <script type="module">
      import { NetworkView, parseLog } from "/network-view/network-view.js";
      const view = new NetworkView(document.getElementById("nv-root"), { live: true });
      window.view = view;
      let last = 0, ready = false, buffer = [];
      const apply = (ev) => { if (ev.seq > last) { last = ev.seq; view.push(ev); } };
      window.addEventListener("phx:nv", (e) => ready ? apply(e.detail) : buffer.push(e.detail));
      const text = await (await fetch("/view/log.jsonl")).text();
      for (const ev of parseLog(text)) apply(ev);
      ready = true;
      buffer.sort((a, b) => a.seq - b.seq).forEach(apply);
    </script>
    """
  end
end
