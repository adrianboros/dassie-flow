defmodule OrchestratorWeb.PayerLive do
  @moduledoc """
  The payer's screen: review what the family owes, start one payment, approve it in the wallet,
  return and see the status.

  The approval is Dassie's own, outside this app (`designs/periphery.md` §6 as the plan records
  it; here only the observable steps):

  - A **core** node's interaction URL is the node's own wallet consent page: one link.
  - A **periphery** node's interaction URL is served through its front door, which shows a
    waiting page that follows the grant's state; the owner approves in their wallet, opened in a
    second tab at the node's own port on `localhost`, signed in with a passphrase. When the grant
    is decided, the waiting page sends the browser to the finish URI, which is this app's
    `/finish`. This screen shows both links, in that order.

  Money is never learned here: the screen shows what reconciliation applied. A second guardian of
  the same family who opens this screen sees the same attempt and cannot start another (P4).
  """
  use OrchestratorWeb, :live_view

  alias Orchestrator.{Demo, Flow}
  alias Orchestrator.Domain.Totals
  import OrchestratorWeb.UI

  def mount(%{"oid" => oid} = params, _session, socket) do
    if connected?(socket), do: :timer.send_interval(3000, self(), :tick)

    {:ok,
     socket
     |> assign(
       oid: oid,
       page_title: "Pay",
       returned: params["returned"],
       leg: params["leg"],
       payer_mode: if(params["payer"] == "core", do: :core, else: :parent)
     )
     |> load()}
  end

  def handle_params(params, _uri, socket),
    do: {:noreply, socket |> assign(returned: params["returned"], leg: params["leg"]) |> load()}

  def handle_info(:tick, socket) do
    if socket.assigns.active do
      Flow.refresh(socket.assigns.oid)

      if (s = socket.assigns.session) && s[:outgoing],
        do: Flow.read_outgoing(socket.assigns.active.id)
    end

    {:noreply, load(socket)}
  end

  def handle_event("pay", _params, socket) do
    socket =
      case Flow.start_payment(socket.assigns.oid,
             payer: payer_for(socket.assigns),
             leg: socket.assigns.leg
           ) do
        {:ok, _aid} ->
          put_flash(socket, :info, "Payment started. Approve it in your wallet.")

        {:error, {:active_attempt, _}} ->
          put_flash(socket, :error, "A payment is already in progress for this family.")

        {:error, {:authorise, _aid, e}} ->
          put_flash(socket, :error, "Your wallet did not take the request: #{e["message"]}")

        {:error, other} ->
          put_flash(socket, :error, "Could not start: #{inspect(other)}")
      end

    # A banner about an earlier return belongs to the attempt that is over.
    {:noreply, socket |> assign(returned: nil) |> load()}
  end

  # Again after an error, or for what is still due after a failed payment, a refused or lapsed
  # consent or a callback that could not be used: on the same attempt and request, for what the
  # request still expects once the collector's wallet has been read.
  # The attempt is read again after the refresh: one that has just completed, expired or failed
  # is not asked about again, and neither is one whose request expects nothing more.
  def handle_event("ask_again", _params, socket) do
    if a = socket.assigns.active do
      Flow.refresh(socket.assigns.oid)
      l = Flow.ledger()

      with %{id: id} = now <- Flow.active_attempt(l, socket.assigns.oid, socket.assigns.leg),
           true <- id == a.id,
           true <- now.requested - received_on(l, now) > 0 do
        Flow.authorise(a.id, payer: payer_for(socket.assigns))
      end
    end

    {:noreply, socket |> assign(returned: nil) |> load()}
  end

  def handle_event("check", _params, socket) do
    Flow.refresh(socket.assigns.oid)
    {:noreply, load(socket)}
  end

  defp load(socket) do
    oid = socket.assigns.oid
    l = Flow.ledger()
    o = Map.fetch!(l.obligations, oid)
    c = Map.fetch!(l.collections, o.collection_id)
    leg = known_leg(c, socket.assigns.leg)
    active = Flow.active_attempt(l, oid, leg)
    attempts = l |> Flow.obligation_attempts(oid) |> Enum.filter(&(&1.leg == leg))
    session = active && Flow.session(active.id)
    # The latest attempt's diagnostics, active or not: a callback that comes back after its
    # attempt ended (expired, failed) still has a reason to show.
    last_session = attempts != [] && Flow.session(hd(attempts).id)

    payer =
      (session && session[:payer]) ||
        payer_for(%{oid: oid, payer_mode: socket.assigns.payer_mode})

    page = payer && Demo.wallet_page(payer)

    assign(socket,
      leg: leg,
      o: o,
      c: c,
      view: leg_view(Totals.view(l, oid, :guardian), leg),
      all_legs: c.legs != nil && Totals.view(l, oid, :guardian).legs,
      collector: Orchestrator.Domain.Collection.collector(c, leg),
      active: active,
      attempts: attempts,
      session: session,
      last_session: last_session || %{},
      payer: payer,
      page: page,
      periphery?: page != nil and page.periphery?,
      lapsed?: consent_lapsed?(session)
    )
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} title="Pay" back="/">
      <div class="flow-card">
        <div class="flow-row">
          <h2>{@c.purpose}</h2>
          <.chip tone={status_tone(@view, @active)}>{status(@view, @active)}</.chip>
        </div>
        <p class="flow-sub">
          Family {@o.family_id} · {Enum.join(Demo.guardians(@o.family_id), ", ")}
        </p>
        <div class="flow-big" id="amount-due">{money(@view.outstanding, @c.asset.code)}</div>
        <p class="flow-sub">
          still to pay, of {money(@view.owed, @c.asset.code)} · due {@c.due_date}
        </p>
        <div class="flow-list">
          <div :for={l <- @o.lines} class="flow-row flow-item">
            <span>
              {l.label}{if @leg, do: " (the #{@leg} part of #{money(l.amount, @c.asset.code)})"}
            </span>
            <span>
              {money(
                if(@leg,
                  do: Orchestrator.Domain.ContributionObligation.line_amount(l, @leg),
                  else: l.amount
                ),
                @c.asset.code
              )}
            </span>
          </div>
        </div>
        <p class="flow-sub">
          <span :if={@collector}>
            To {@collector.id} at {host_of(@collector.wallet_address)}{if @leg,
              do: " (the #{@leg} part)"}.
          </span>
          You pay from {if @payer,
            do: host_of(@payer),
            else: "—"}, in your own wallet.
        </p>
      </div>

      <div :if={@all_legs} class="flow-card" id="legs">
        <h2>Two receivers, paid one at a time</h2>
        <p class="flow-sub">
          Each part is its own payment to its own wallet. One can be paid, or fail, without the
          other.
        </p>
        <div :for={{id, lv} <- Enum.sort(@all_legs)} class="flow-row flow-item" id={"leg-#{id}"}>
          <span>
            {id}: {money(lv.applied, @c.asset.code)} of {money(lv.owed, @c.asset.code)}
          </span>
          <a :if={@leg != id} class="flow-btn flow-btn-quiet" href={pay_path(@oid, id, @payer_mode)}>
            {if lv.outstanding == 0, do: "View", else: "Pay"} the {id} part
          </a>
          <strong :if={@leg == id}>selected</strong>
        </div>
      </div>

      <div :if={@returned == "ok"} class="flow-note" id="returned-ok">
        You approved the payment and came back. It is on its way; the status below follows the
        collector's confirmation.
      </div>
      <div :if={@returned == "error"} class="flow-err" id="returned-error">
        The approval could not be used: {error_text(@session || @last_session)}
      </div>

      <div :if={@view.state == :paid} class="flow-card" id="receipt">
        <h2>Paid</h2>
        <p class="flow-sub">
          The collector's wallet confirmed {money(@view.applied, @c.asset.code)}. Both guardians see the same.
        </p>
      </div>

      <div
        :if={
          @view.state != :paid and @active == nil and @payer != nil and
            (@leg != nil or @all_legs == false)
        }
        class="flow-card"
      >
        <.mode_switch oid={@oid} mode={@payer_mode} leg={@leg} />
        <button class="flow-btn" phx-click="pay" id="pay">
          Review and pay {money(@view.outstanding, @c.asset.code)}
        </button>
        <p class="flow-sub">
          You will approve it in your own wallet. Only one payment can be in progress for a family.
        </p>
      </div>

      <div :if={@active != nil} class="flow-card" id="attempt">
        <h2>Payment in progress</h2>
        <div class="flow-row">
          <span>Requested</span><strong>{money(@active.requested, @c.asset.code)}</strong>
        </div>
        <div :if={@session[:quote]} class="flow-note" id="quote">
          Your wallet quoted {amount(@session.quote["debitAmount"])} for {amount(
            @session.quote["receiveAmount"]
          )}: {rate(@session.quote)}. You approve up to {amount(@session[:debit_limit])}, a margin
          in case the rate moves; the payment debits only what it needs.
        </div>

        <%= case stage(@session) do %>
          <% :awaiting_consent -> %>
            <ol class="flow-steps" id="approve-steps">
              <li :if={@periphery?}>
                <strong>Open the approval page</strong>
                <span class="flow-sub">
                  It waits while you approve in your wallet, then brings you back here. If it
                  does not move on (some built-in browsers block its status checks), use the
                  "Back to …" link your wallet shows once you approve: it does the same.
                </span>
                <a
                  class="flow-btn flow-btn-blue"
                  id="open-approval"
                  href={@session.interaction_url}
                  target="_blank"
                  rel="noopener"
                >
                  Open the approval page
                </a>
              </li>
              <li :if={@periphery?}>
                <strong>Open your wallet and approve</strong>
                <span class="flow-sub">
                  Your wallet is on your own node, at {@page.url}. Sign in with your passphrase,
                  find the request and approve it.
                </span>
                <a
                  class="flow-btn flow-btn-blue"
                  id="open-wallet"
                  href={@page.url}
                  target="_blank"
                  rel="noopener"
                >
                  Open my wallet
                </a>
              </li>
              <li :if={!@periphery?}>
                <strong>Approve in your wallet</strong>
                <span class="flow-sub">
                  Your wallet, at {host_of(@session.interaction_url)}, shows what it will pay.
                  Approve, and it brings you back here.
                </span>
                <a class="flow-btn flow-btn-blue" id="open-approval" href={@session.interaction_url}>
                  Approve in my wallet
                </a>
              </li>
              <li>
                <strong>Come back here</strong>
                <span class="flow-sub">
                  This page updates by itself. The approval lapses after 10 minutes
                  ({@session.consent_expires_at}).
                </span>
              </li>
            </ol>
            <div :if={@lapsed?} class="flow-warn" id="consent-lapsed">
              The approval request has lapsed without an answer.
            </div>
            <.ask_rest
              :if={@lapsed? and @active.url != nil}
              due={money(@view.outstanding, @c.asset.code)}
            />
          <% :submitted -> %>
            <div :if={@session[:outgoing]["state"] == "failed"} class="flow-warn" id="payer-failed">
              Your wallet reports that this payment failed. Only the collector's wallet decides
              what arrived; the amount above follows it.
            </div>
            <.ask_rest
              :if={@session[:outgoing]["state"] == "failed" and @active.url != nil}
              due={money(@view.outstanding, @c.asset.code)}
            />
            <div :if={@session[:outgoing]["state"] != "failed"} class="flow-note">
              Approved and sent from your wallet. Waiting for the collector's wallet to confirm.
            </div>
          <% :authorise_failed -> %>
            <div class="flow-err">Your wallet did not take the request: {error_text(@session)}</div>
            <.mode_switch oid={@oid} mode={@payer_mode} leg={@leg} />
            <button class="flow-btn" phx-click="ask_again">Ask my wallet again</button>
          <% _ -> %>
            <div class="flow-warn">{error_text(@session)}</div>
            <.ask_rest :if={@active.url != nil} due={money(@view.outstanding, @c.asset.code)} />
        <% end %>

        <button class="flow-btn flow-btn-quiet" phx-click="check">Check status</button>
      </div>

      <details class="flow-card" id="details">
        <summary>Details</summary>
        <div :for={a <- @attempts} class="flow-item">
          <div class="flow-row">
            <span class="flow-mono">{a.id}</span><.chip tone={attempt_tone(a)}>{a.state}</.chip>
          </div>
          <span class="flow-sub">requested {money(a.requested, @c.asset.code)}</span>
          <span :if={a.url} class="flow-mono">{a.url}</span>
          <span :if={Flow.session(a.id)[:outgoing]} class="flow-sub">
            payer's side: {Flow.session(a.id)[:outgoing]["state"]}, sent {amount(
              Flow.session(a.id)[:outgoing]["sentAmount"]
            )} (diagnostic, in the payer's asset; only the collector's wallet counts)
          </span>
        </div>
        <p :if={@attempts == []} class="flow-sub">No attempt yet.</p>
      </details>
    </Layouts.app>
    """
  end

  attr :due, :string, required: true

  # The way on after a payment that failed, a consent refused or lapsed, or a callback that could
  # not be used, while the attempt is still active: a new approval on the same request.
  defp ask_rest(assigns) do
    ~H"""
    <button class="flow-btn" phx-click="ask_again" id="ask-rest">
      Ask my wallet for the rest ({@due})
    </button>
    <p class="flow-sub">
      Pays what is still due into the same payment request; what already arrived counts.
    </p>
    """
  end

  attr :oid, :string, required: true
  attr :mode, :atom, required: true
  attr :leg, :string, default: nil

  defp mode_switch(assigns) do
    ~H"""
    <div class="flow-row">
      <span class="flow-sub">Pay from</span>
      <span>
        <a :if={@mode == :core} href={pay_path(@oid, @leg, :parent)} id="mode-parent">parent's own node</a>
        <strong :if={@mode == :parent}>parent's own node</strong>
        ·
        <a :if={@mode == :parent} href={pay_path(@oid, @leg, :core)} id="mode-core">Kidgarten node</a>
        <strong :if={@mode == :core}>Kidgarten node</strong>
      </span>
    </div>
    """
  end

  # In a split the screen shows one leg at a time: that leg's own amounts and state (a decision of
  # this screen; the rules compute them per leg, `money-rules.md` §5).
  defp leg_view(view, nil), do: view

  defp leg_view(view, leg) do
    lv = Map.fetch!(view.legs, leg)

    %{
      view
      | owed: lv.owed,
        applied: lv.applied,
        received: lv.applied,
        outstanding: lv.outstanding,
        state: if(lv.outstanding == 0, do: :paid, else: :open)
    }
  end

  # A leg the collection has, or nil: a split's screen without a leg shows the picker, and a leg
  # that a link or a hand-typed URL names wrongly is dropped rather than failing the page.
  defp known_leg(c, leg) when is_binary(leg) do
    if leg in Orchestrator.Domain.Collection.leg_ids(c), do: leg
  end

  defp known_leg(_c, _leg), do: nil

  defp received_on(l, a), do: (Map.get(l.receipts, a.url) || %{amount: 0}).amount

  @doc """
  The payer screen's path for an obligation, keeping the leg (in a split) and the payer mode, so
  that switching one does not drop the other.
  """
  def pay_path(oid, leg, mode, extra \\ []) do
    query =
      extra ++
        if(leg, do: [{"leg", leg}], else: []) ++
        if(mode == :core, do: [{"payer", "core"}], else: [])

    if query == [], do: "/pay/#{oid}", else: "/pay/#{oid}?" <> URI.encode_query(query)
  end

  defp payer_for(%{oid: oid, payer_mode: :core}), do: Demo.core_payer_wallet(oid)
  defp payer_for(%{oid: oid}), do: Demo.payer_wallet(oid)

  defp stage(%{stage: s}), do: s
  defp stage(_), do: nil

  defp error_text(%{error: %{"message" => m, "code" => c}}), do: "#{m} (#{c})"

  defp error_text(s) when s == nil or s == %{},
    do: "this app no longer knows how the approval went (it was restarted)"

  defp error_text(_), do: "no detail"

  defp consent_lapsed?(%{stage: :awaiting_consent, consent_expires_at: at}) when is_binary(at) do
    case DateTime.from_iso8601(at) do
      {:ok, t, _} -> DateTime.compare(DateTime.utc_now(), t) == :gt
      _ -> false
    end
  end

  defp consent_lapsed?(_), do: false

  defp status(%{state: :paid}, _), do: "paid"
  defp status(_, %{state: :receiving}), do: "arriving"
  defp status(_, %{state: :open}), do: "in progress"
  defp status(_, %{}), do: "in progress"
  defp status(%{received: r}, _) when r > 0, do: "part paid"
  defp status(_, _), do: "unpaid"

  defp status_tone(%{state: :paid}, _), do: :good
  defp status_tone(_, %{}), do: :wait
  defp status_tone(_, _), do: :neutral

  defp attempt_tone(%{state: :complete}), do: :good
  defp attempt_tone(%{state: s}) when s in [:expired, :failed], do: :bad
  defp attempt_tone(_), do: :wait
end
