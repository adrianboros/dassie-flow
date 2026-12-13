defmodule OrchestratorWeb.OrganiserLive do
  @moduledoc """
  The organiser's screen: a collection's family totals (computed from receipts each time), each
  family's status, a reconcile button, and the reminder for families that are overdue with
  nothing in progress. A reminder is re-checked at the moment it is sent (`money-rules.md` P20).
  """
  use OrchestratorWeb, :live_view

  alias Orchestrator.{Demo, Flow}
  alias Orchestrator.Domain.{Ledger, Totals}
  import OrchestratorWeb.UI

  def mount(%{"cid" => cid}, _session, socket) do
    if connected?(socket), do: :timer.send_interval(5000, self(), :tick)

    {:ok,
     socket
     |> assign(cid: cid, page_title: "Organiser", sent: nil, shown: [])
     |> load()}
  end

  def handle_info(:tick, socket), do: {:noreply, load(socket)}

  def handle_event("reconcile", _params, socket) do
    Flow.reconcile(socket.assigns.cid)
    {:noreply, load(socket)}
  end

  def handle_event("remind", _params, socket) do
    # `shown` is the list computed when the screen was drawn; the act re-checks each family.
    sent = Flow.send_reminders(socket.assigns.shown)
    {:noreply, socket |> assign(sent: sent) |> load()}
  end

  defp load(socket) do
    cid = socket.assigns.cid
    l = Flow.ledger()
    c = Map.fetch!(l.collections, cid)

    rows =
      for o <- Totals.obligations_of(l, cid) do
        %{
          o: o,
          state: Totals.state(l, o),
          owed: Totals.owed(l, o),
          received: Totals.received(l, o),
          outstanding: Totals.outstanding(l, o),
          # In a split each leg has its own attempts: the row shows any leg's active one.
          attempt: Enum.find_value(Totals.legs(l, o), &Ledger.active_attempt(l, o.id, &1)),
          legs: if(c.legs, do: Totals.view(l, o.id, :organiser).legs),
          live: Demo.payer_wallet(o.id) != nil,
          reminded: Enum.count(l.reminders, &(&1.obligation_id == o.id))
        }
      end

    assign(socket,
      collection: c,
      totals: Totals.collection(l, cid),
      rows: rows,
      shown: Ledger.reminder_list(l, cid, Demo.today()),
      today: Demo.today()
    )
  end

  # Simulated: recorded in the ledger, delivered nowhere (no message channel in this demo).
  defp reminded_text([]), do: "No reminder recorded: no family was eligible when checked again."

  defp reminded_text(sent) do
    n = length(sent)

    "Reminders recorded for #{n} #{if n == 1, do: "family", else: "families"} " <>
      "(not delivered: no message channel in this demo): #{Enum.join(sent, ", ")}."
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} title="Organiser" back="/">
      <div class="flow-card">
        <h2>{@collection.purpose}</h2>
        <p class="flow-sub">
          Collector {collectors(@collection)} · due {@collection.due_date}
        </p>
        <div class="flow-stats">
          <.stat label="Received" value={money(@totals.received, @collection.asset.code)} />
          <.stat label="Still due" value={money(@totals.outstanding, @collection.asset.code)} />
          <.stat label="Owed in all" value={money(@totals.owed, @collection.asset.code)} />
          <.stat label="Families paid" value={"#{@totals.paid} of #{length(@rows)}"} />
        </div>
        <a :if={@collection.target} class="flow-btn flow-btn-quiet" href={"/progress/#{@cid}"}>
          Fundraiser progress
        </a>
        <button class="flow-btn flow-btn-quiet" phx-click="reconcile" id="reconcile">
          Check the collector's wallet now
        </button>
      </div>

      <div class="flow-card" id="reminders">
        <h2>Reminders</h2>
        <p class="flow-sub">
          For families overdue on {@today} with no payment in progress. The list is checked again
          when you record them. This demo has no message channel: a reminder is recorded here and
          delivered to no one.
        </p>
        <div :if={@shown == []} class="flow-note">No family needs a reminder.</div>
        <div :for={oid <- @shown} class="flow-row">
          <span>{@collection.id}: {oid}</span>
          <.chip tone={:wait}>overdue</.chip>
        </div>
        <button :if={@shown != []} class="flow-btn" phx-click="remind" id="send-reminders">
          Record {length(@shown)} reminder{if length(@shown) != 1, do: "s"}
        </button>
        <div :if={@sent != nil} class="flow-note" id="reminders-sent">
          {reminded_text(@sent)}
        </div>
      </div>

      <div class="flow-card">
        <h2>Families</h2>
        <div class="flow-list">
          <div :for={r <- @rows} class="flow-item" id={"row-#{r.o.id}"}>
            <div class="flow-row">
              <strong>{r.o.family_id}</strong>
              <.chip tone={tone(r)}>{label(r)}</.chip>
            </div>
            <div class="flow-sub">
              {Enum.join(Demo.guardians(r.o.family_id), ", ")}
            </div>
            <div class="flow-row">
              <span>{money(r.received, @collection.asset.code)} of {money(
                r.owed,
                @collection.asset.code
              )}</span>
              <span :if={r.reminded > 0} class="flow-sub">reminded {r.reminded}×</span>
            </div>
            <div
              :for={{leg, lv} <- Enum.sort(r.legs || %{})}
              class="flow-row flow-sub"
              id={"row-#{r.o.id}-#{leg}"}
            >
              <span>{leg}: {money(lv.applied, @collection.asset.code)} of {money(
                lv.owed,
                @collection.asset.code
              )}</span>
              <span>{if lv.outstanding == 0,
                do: "paid",
                else: "#{money(lv.outstanding, @collection.asset.code)} still due"}</span>
            </div>
            <a :if={r.live} class="flow-sub" href={"/pay/#{r.o.id}"}>Open the payer's screen</a>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp label(%{state: :paid}), do: "paid"
  defp label(%{attempt: %{state: :receiving}}), do: "arriving"
  defp label(%{attempt: %{}}), do: "payment started"
  defp label(%{received: r}) when r > 0, do: "part paid"
  defp label(_), do: "unpaid"

  defp tone(%{state: :paid}), do: :good
  defp tone(%{attempt: %{}}), do: :wait
  defp tone(%{received: r}) when r > 0, do: :wait
  defp tone(_), do: :neutral
end
