defmodule OrchestratorWeb.NetworkViewController do
  @moduledoc "The recorded events so far, as the log's own JSON lines (`notes/network-view-events.md`)."
  use OrchestratorWeb, :controller

  def log(conn, _params) do
    body = Orchestrator.NetworkView.events() |> Enum.map_join(&(Jason.encode!(&1) <> "\n"))

    conn
    |> put_resp_content_type("application/x-ndjson")
    |> send_resp(200, body)
  end
end
