defmodule Orchestrator.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children =
      [
        OrchestratorWeb.Telemetry,
        {DNSCluster, query: Application.get_env(:orchestrator, :dns_cluster_query) || :ignore},
        {Phoenix.PubSub, name: Orchestrator.PubSub}
        # Start a worker by calling: Orchestrator.Worker.start_link(arg)
        # {Orchestrator.Worker, arg},
        # Start to serve requests, typically the last entry
      ] ++ demo_children() ++ [OrchestratorWeb.Endpoint]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Orchestrator.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # The adapter and the seeded store, only when a demo network is configured (`Orchestrator.Demo`).
  defp demo_children,
    do: if(Orchestrator.Demo.enabled?(), do: Orchestrator.Demo.children(), else: [])

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    OrchestratorWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
