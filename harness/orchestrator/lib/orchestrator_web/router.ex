defmodule OrchestratorWeb.Router do
  use OrchestratorWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {OrchestratorWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  # The harness's Open Payments client identity, fetched by the nodes (no session, no HTML).
  scope "/", OrchestratorWeb do
    get "/client", ClientController, :wallet
    get "/client/jwks.json", ClientController, :jwks
  end

  scope "/", OrchestratorWeb do
    pipe_through :browser

    get "/finish", FinishController, :show
    get "/view/log.jsonl", NetworkViewController, :log

    live "/", HomeLive
    live "/organiser/:cid", OrganiserLive
    live "/pay/:oid", PayerLive
    live "/progress/:cid", ProgressLive
    live "/view", NetworkViewLive
  end
end
