import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/orchestrator start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :orchestrator, OrchestratorWeb.Endpoint, server: true
end

config :orchestrator, OrchestratorWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :orchestrator, OrchestratorWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/orchestrator_web/router\.ex$"E,
        ~r"lib/orchestrator_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() == :prod do
  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :orchestrator, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :orchestrator, OrchestratorWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :orchestrator, OrchestratorWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :orchestrator, OrchestratorWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end

# The demo network (see README.md, "Running against the demo network"). Everything is read from
# the environment, so nothing about a run is committed.
if System.get_env("ORCH_FIXTURES") do
  config :orchestrator, :fixtures_dir, System.get_env("ORCH_FIXTURES")
end

if System.get_env("ORCH_DEMO") do
  state = System.fetch_env!("ORCH_STATE")
  port = String.to_integer(System.get_env("ORCH_PORT", "4443"))

  config :orchestrator, :demo,
    offset: String.to_integer(System.fetch_env!("ORCH_OFFSET")),
    public_url: "https://localhost:#{port}",
    key_file: Path.join(state, "client-ed25519.pem"),
    chain: System.get_env("ORCH_CHAIN") == "1",
    collections:
      System.get_env("ORCH_COLLECTIONS") &&
        String.split(System.get_env("ORCH_COLLECTIONS"), ",", trim: true),
    today: System.get_env("ORCH_TODAY") && Date.from_iso8601!(System.get_env("ORCH_TODAY")),
    # The network view's recorder (notes/network-view-events.md): ORCH_NV_LOG is the run log it
    # writes, ORCH_NV_FEED the comma-separated feed files it tails (harness/network-view-feed/).
    network_view: [
      run: System.get_env("ORCH_NV_RUN", "demo run"),
      log: System.get_env("ORCH_NV_LOG"),
      feed: (System.get_env("ORCH_NV_FEED") || "") |> String.split(",", trim: true)
    ]

  config :orchestrator, Orchestrator.Provider.OpenPayments,
    front_door_domain: "kidgarten.localhost",
    # Optional: set when nothing serves the front door's names on port 443 (no proxy there).
    front_door_port:
      System.get_env("ORCH_FRONT_DOOR_PORT") &&
        String.to_integer(System.get_env("ORCH_FRONT_DOOR_PORT")),
    record_file: System.get_env("ORCH_RECORD")

  config :orchestrator, OrchestratorWeb.Endpoint,
    server: true,
    url: [host: "localhost", port: port, scheme: "https"],
    http: false,
    https: [
      ip: {127, 0, 0, 1},
      port: port,
      certfile: Path.join(state, "cert.pem"),
      keyfile: Path.join(state, "key.pem")
    ]
end
