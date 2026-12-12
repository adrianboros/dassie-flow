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

    oid =
      aid &&
        Store.read(Orchestrator.Demo.store(), fn l ->
          l.attempts[aid] && l.attempts[aid].obligation_id
        end)

    if oid,
      do: redirect(conn, to: "/pay/#{oid}?returned=#{result}"),
      else:
        conn
        |> put_status(404)
        |> text("This approval does not belong to a payment of this harness.")
  end
end
