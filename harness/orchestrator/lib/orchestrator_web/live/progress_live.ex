defmodule OrchestratorWeb.ProgressLive do
  @moduledoc """
  The fundraiser's progress screen (D10). The target is a progress rule, not an escrow:
  progress is every amount received, nothing is held back, and reaching the target closes
  nothing (`money-rules.md` §5; owner decision of 8 Dec). Pledges are shown apart and are never
  counted as progress.
  """
  use OrchestratorWeb, :live_view

  alias Orchestrator.Flow
  alias Orchestrator.Domain.Totals
  import OrchestratorWeb.UI

  def mount(%{"cid" => cid}, _session, socket) do
    if connected?(socket), do: :timer.send_interval(5000, self(), :tick)
    {:ok, socket |> assign(cid: cid, page_title: "Fundraiser progress") |> load()}
  end

  def handle_info(:tick, socket), do: {:noreply, load(socket)}

  def handle_event("reconcile", _params, socket) do
    Flow.reconcile(socket.assigns.cid)
    {:noreply, load(socket)}
  end

  defp load(socket) do
    l = Flow.ledger()
    cid = socket.assigns.cid
    c = Map.fetch!(l.collections, cid)
    t = Totals.collection(l, cid)
    pct = if c.target && c.target > 0, do: min(100, div(t.progress * 100, c.target)), else: 0

    givers =
      Totals.obligations_of(l, cid) |> Enum.count(&(Totals.received(l, &1, nil) > 0))

    assign(socket, collection: c, totals: t, pct: pct, givers: givers)
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} title="Fundraiser" back="/">
      <div class="flow-card">
        <h2>{@collection.purpose}</h2>
        <div class="flow-big" id="progress-amount">
          {money(@totals.progress, @collection.asset.code)}
        </div>
        <p class="flow-sub">
          received of a target of {money(@collection.target, @collection.asset.code)}
        </p>
        <div class="flow-bar-track">
          <div class="flow-bar-fill" style={"width: #{@pct}%"}></div>
        </div>
        <div class="flow-row">
          <span>{@pct}% of the target</span>
          <.chip :if={@totals.target_reached} tone={:good}>target reached</.chip>
          <.chip :if={!@totals.target_reached} tone={:info}>open</.chip>
        </div>
        <div class="flow-stats">
          <.stat label="Contributions" value={"#{@givers}"} />
          <.stat
            label="Pledged, not paid"
            value={money(max(@totals.owed - @totals.applied, 0), @collection.asset.code)}
          />
        </div>
      </div>
      <div class="flow-note">
        The target is a goal, not a deposit. Only money that has arrived counts as progress; nothing
        is held back, and the collection stays open after the target is reached. Pledges are shown
        apart and never counted as progress.
      </div>
      <button class="flow-btn flow-btn-quiet" phx-click="reconcile">Check the collector's wallet now</button>
      <a class="flow-btn flow-btn-quiet" href={"/organiser/#{@cid}"}>Organiser's view</a>
    </Layouts.app>
    """
  end
end
