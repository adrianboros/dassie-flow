defmodule Orchestrator.Demo do
  @moduledoc """
  The harness wired to a running demo network: the Open Payments adapter, a store seeded from the
  fixtures, and the facts the screens need (who pays an obligation, which port a node's wallet is
  on). Started by the application when `config :orchestrator, :demo` is set (`config/runtime.exs`
  reads it from the environment, see the README).

  Design choices, none a fact about Dassie:

  - The fixtures name the demo network at port offset 21000 (`notes/demo-network.md`); a run uses
    another offset, so the wallet addresses are rewritten **in memory** to the run's ports. The
    fixture files are read and never written (`Orchestrator.Fixtures`).
  - Four collections are seeded by default (two more with `ORCH_CHAIN=1`, see `collections/0`): `d1-direct` (D1), `trip` (D2), `d10-fundraiser` (D10) and `d3-split` (D3, two legs).
  - The payer of an obligation is the live wallet the fixture names for it; an obligation with no
    live payer cannot be paid from the screens.
  - "Today" for due dates is `:today` (default: the UTC date now). A reminder goes only to an
    overdue obligation (`money-rules.md` §5), so a run that shows one sets a date after the due
    date; the screens print the date they use.
  """

  alias Orchestrator.Domain.Ledger
  alias Orchestrator.Fixtures
  alias Orchestrator.Provider.OpenPayments, as: Adapter

  @collections ["d1-direct", "trip", "d10-fundraiser", "d3-split"]
  # S3 (`notes/scenario-ideas.md`): the teacher's trip collection (collector d9) and the deposit she
  # forwards (collector d6, payer d9). Optional; never part of the ten-minute script.
  @chain ["chain-trip", "chain-deposit"]
  @store Orchestrator.Store
  @adapter Orchestrator.Provider.OpenPayments.Server

  def enabled?, do: Application.get_env(:orchestrator, :demo) != nil
  def config, do: Application.fetch_env!(:orchestrator, :demo)
  def store, do: @store

  @doc """
  The collections the screens show: the four of the ten-minute script by default. A run may name
  others with `:collections` in the demo config (`ORCH_COLLECTIONS`, a comma-separated list of
  fixture ids) or add the chain pair with `ORCH_CHAIN=1` (`@chain`). Without either the list is
  exactly what it was before the chain scenario existed.
  """
  def collections do
    cfg = if enabled?(), do: config(), else: []

    case Keyword.get(cfg, :collections) do
      nil -> @collections ++ if(Keyword.get(cfg, :chain), do: @chain, else: [])
      ids -> ids
    end
  end

  def today do
    case Keyword.get(config(), :today) do
      nil -> Date.utc_today()
      d -> d
    end
  end

  def public_url, do: Keyword.fetch!(config(), :public_url)
  def finish_uri, do: public_url() <> "/finish"

  @doc "Child specs: the adapter, then the store holding the seeded ledger."
  def children do
    cfg = config()

    {:ok, key} =
      Elixir.OpenPayments.Key.from_file(Keyword.fetch!(cfg, :key_file), "dassie-flow-harness")

    ledger = install(cfg)

    :persistent_term.put(
      {__MODULE__, :jwk},
      key |> Elixir.OpenPayments.Key.public_jwk() |> Elixir.OpenPayments.Types.JWK.to_map()
    )

    [
      %{
        id: @adapter,
        start:
          {Adapter, :start_link,
           [[key: key, client_wallet: public_url() <> "/client", name: @adapter]]}
      },
      Orchestrator.Flow.sessions_child(),
      {Orchestrator.NetworkView, Keyword.get(cfg, :network_view, [])},
      {Orchestrator.Store, name: @store, ledger: ledger, provider: {Adapter, @adapter}}
    ]
  end

  @doc """
  Loads the fixtures with this run's wallet addresses, records the live payers and the set for
  the screens, and returns the seeded ledger. `children/0` uses it; screen tests call it with a
  mock provider in place of the adapter.
  """
  def install(cfg \\ config()) do
    set = fixtures(cfg)
    :persistent_term.put({__MODULE__, :payers}, payers(set))
    :persistent_term.put({__MODULE__, :set}, set)
    Fixtures.seed(Ledger.new(), set, collections())
  end

  def jwk, do: :persistent_term.get({__MODULE__, :jwk})

  @doc "The wallet address the fixtures name as paying the obligation (a parent's node), or nil."
  def payer_wallet(oid), do: :persistent_term.get({__MODULE__, :payers}) |> Map.get(oid)

  @doc """
  The Kidgarten core node's wallet address in the obligation's asset (design choice, a dev-run
  alternative to the parent's periphery node: a periphery node's wallet cannot yet pay over Open
  Payments in a run without port 443, `evidence/s4-2-runs.md`). Nil when the obligation has no
  live payer.
  """
  def core_payer_wallet(oid) do
    if payer_wallet(oid) do
      l = Orchestrator.Store.ledger(@store)
      c = l.collections[l.obligations[oid].collection_id]
      path = if c.asset.code == "XRP", do: "xrp", else: "dsusd"
      "https://d5.localhost:#{5005 + Keyword.fetch!(config(), :offset)}/pay/#{path}"
    end
  end

  @doc "The loaded fixture set, wallet addresses rewritten to this run."
  def set, do: :persistent_term.get({__MODULE__, :set})

  @doc "Display names of a family's guardians."
  def guardians(family_id) do
    set().files
    |> Map.values()
    |> Enum.flat_map(&Map.get(&1, "members", []))
    |> Enum.filter(&(&1["family"] == family_id))
    |> Enum.map(& &1["displayName"])
  end

  @doc """
  Where a wallet address's owner signs in: `%{node, url, periphery?}`, or nil. A core node's
  wallet page is at `https://dN.localhost:<port>/`, a periphery node's at
  `https://localhost:<port>/` (*source:* `notes/running-the-dev-network.md`, "Which hostnames
  pages and wallets use").
  """
  def wallet_page(address) do
    offset = Keyword.fetch!(config(), :offset)

    node =
      case Enum.find(Map.values(set().by["wallets"]), &(&1["address"] == address)) do
        %{"node" => node} -> node
        nil -> with [_, n] <- Regex.run(~r{//d(\d+)\.localhost:}, address), do: "d" <> n
      end

    with "d" <> n <- node, {n, ""} <- Integer.parse(n) do
      host = if n in 1..7, do: "d#{n}.localhost", else: "localhost"
      %{node: node, url: "https://#{host}:#{5000 + n + offset}/", periphery?: n >= 8}
    else
      _ -> nil
    end
  end

  # --- fixtures, rewritten ---------------------------------------------------------------------

  defp fixtures(cfg) do
    offset = Keyword.fetch!(cfg, :offset)
    set = Fixtures.load()

    wallets =
      Map.new(set.by["wallets"], fn {id, w} ->
        {id, Map.update!(w, "address", &rewrite(&1, offset))}
      end)

    put_in(set, [:by, "wallets"], wallets)
  end

  # `https://d6.localhost:26006/…` (offset 21000) → this run's port for node 6.
  defp rewrite(address, offset) do
    Regex.replace(~r/(localhost):26(\d{3})\//, address, fn _, host, n ->
      "#{host}:#{5000 + String.to_integer(n) + offset}/"
    end)
  end

  defp payers(set) do
    set.files
    |> Map.values()
    |> Enum.flat_map(&Map.get(&1, "obligations", []))
    |> Enum.filter(&(get_in(&1, ["payer", "mode"]) == "live"))
    |> Map.new(&{&1["id"], set.by["wallets"][&1["payer"]["wallet"]]["address"]})
  end
end
