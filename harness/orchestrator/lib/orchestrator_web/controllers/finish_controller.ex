defmodule OrchestratorWeb.FinishController do
  @moduledoc """
  Where the payer's wallet sends the browser after consent (the grant's finish URI). It hands the
  query to `Orchestrator.Flow.finish/1`, which verifies the interaction hash and continues the
  grant, then sends the browser on to the payer screen of the obligation.
  """
  use OrchestratorWeb, :controller

  alias Orchestrator.{Flow, Store}

  def show(conn, params) do
    {result, aid} =
      case Flow.finish(params) do
        {:ok, aid} -> {"ok", aid}
        {:error, _reason, aid} -> {"error", aid}
      end

    # The obligation and, in a split, the leg the attempt belongs to: the screen shows one leg.
    {oid, leg} =
      (aid &&
         Store.read(Orchestrator.Demo.store(), fn l ->
           a = l.attempts[aid]
           a && {a.obligation_id, a.leg}
         end)) || {nil, nil}

    if oid,
      do:
        redirect(conn,
          to: OrchestratorWeb.PayerLive.pay_path(oid, leg, mode(aid, oid), [{"returned", result}])
        ),
      else:
        conn
        |> put_status(404)
        |> text("This approval does not belong to a payment of this harness.")
  end

  # The payer mode the attempt was started in, so the screen comes back as it was left.
  defp mode(aid, oid) do
    payer = Flow.session(aid)[:payer]

    if payer != nil and payer == Orchestrator.Demo.core_payer_wallet(oid),
      do: :core,
      else: :parent
  end
end
