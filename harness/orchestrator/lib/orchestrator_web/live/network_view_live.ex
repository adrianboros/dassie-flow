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
      // The log is fetched before the socket subscribes, and a reconnect loses what was written
      // meanwhile: a pushed event that leaves a gap in `seq` fetches the log again first.
      let last = 0, busy = true, buffer = [];
      const apply = (ev) => { if (ev.seq > last) { last = ev.seq; view.push(ev); } };
      const flush = () => { const b = buffer; buffer = []; b.sort((a, c) => a.seq - c.seq).forEach(apply); };
      const catchUp = async () => {
        busy = true;
        // A fetch that failed keeps the buffer, so the next pushed event tries again.
        try { for (const ev of parseLog(await (await fetch("/view/log.jsonl")).text())) apply(ev); flush(); }
        catch (e) { console.warn("network view: could not fetch the log", e); }
        finally { busy = false; }
      };
      window.addEventListener("phx:nv", (e) => {
        buffer.push(e.detail);
        if (busy) return;
        if (Math.min(...buffer.map((ev) => ev.seq)) > last + 1) catchUp(); else flush();
      });
      await catchUp();
    </script>
    """
  end
end
