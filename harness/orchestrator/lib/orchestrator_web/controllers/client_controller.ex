defmodule OrchestratorWeb.ClientController do
  @moduledoc """
  The harness's own Open Payments client identity: a wallet address document and its key set, as a
  Dassie node fetches them when a grant request names this client (*source:* Dassie
  `tests/e2e/third_party_test.ts`, `serveClient`; S2.3's check served the same two documents).
  """
  use OrchestratorWeb, :controller

  def wallet(conn, _params) do
    origin = Orchestrator.Demo.public_url()

    json(conn, %{
      "id" => origin <> "/client",
      "publicName" => "Dassie Flow harness",
      "assetCode" => "USD",
      "assetScale" => 9,
      "authServer" => origin <> "/auth",
      "resourceServer" => origin
    })
  end

  def jwks(conn, _params), do: json(conn, %{"keys" => [Orchestrator.Demo.jwk()]})
end
