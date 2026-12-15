defmodule OrchestratorWeb.HomeLive do
  @moduledoc "The front page: the three collections of the demo, each with the screens that show it."
  use OrchestratorWeb, :live_view

  alias Orchestrator.{Demo, Flow}
  alias Orchestrator.Domain.Totals
  import OrchestratorWeb.UI

  @titles %{
    "d1-direct" => {"D1", "Direct payment, parent to association"},
    "trip" => {"D2", "School trip, family payments"},
    "d10-fundraiser" => {"D10", "Fundraiser with a target"},
    "d3-split" => {"D3", "Split expense: school and association"},
    "chain-trip" => {"S3a", "Trip money, collected by the teacher"},
    "chain-deposit" => {"S3b", "Trip deposit, forwarded to the kindergarten"}
  }

  def mount(_params, _session, socket) do
    l = Flow.ledger()

    cards =
      for cid <- Demo.collections() do
        c = l.collections[cid]
        {code, name} = Map.get(@titles, cid, {"", cid})

        live =
          for o <- Enum.sort_by(Totals.obligations_of(l, cid), & &1.id),
              Demo.payer_wallet(o.id),
              do: o.id

        %{
          cid: cid,
          code: code,
          name: name,
          collection: c,
          totals: Totals.collection(l, cid),
          live: live
        }
      end

    {:ok, assign(socket, cards: cards, page_title: "Dassie Flow")}
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} title="Dassie Flow">
      <p class="flow-sub">
        Collections on a local Dassie network, paid over Open Payments from the payer's own wallet.
      </p>
      <div :for={card <- @cards} class="flow-card" id={"card-#{card.cid}"}>
        <div class="flow-row">
          <h2>{card.name}</h2>
          <.chip tone={:info}>{card.code}</.chip>
        </div>
        <p class="flow-sub">
          {card.collection.purpose} · collector {collectors(card.collection)}
        </p>
        <div class="flow-stats">
          <.stat label="Received" value={money(card.totals.received, card.collection.asset.code)} />
          <.stat label="Owed" value={money(card.totals.owed, card.collection.asset.code)} />
        </div>
        <a class="flow-btn flow-btn-blue" href={"/organiser/#{card.cid}"}>Organiser</a>
        <a :if={card.collection.target} class="flow-btn flow-btn-quiet" href={"/progress/#{card.cid}"}>
          Fundraiser progress
        </a>
        <a :for={oid <- card.live} class="flow-btn flow-btn-quiet" href={"/pay/#{oid}"}>
          Pay as {oid}
        </a>
      </div>
    </Layouts.app>
    """
  end
end
