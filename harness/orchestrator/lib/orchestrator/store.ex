defmodule Orchestrator.Store do
  @moduledoc """
  The orchestrator's store: one process holding one `Orchestrator.Domain.Ledger` and the provider
  it uses. Every change is one call that applies a ledger function inside the process, so each is
  atomic: in particular the one-active-attempt check and the insert of a new attempt are one step
  (`notes/money-rules.md` §4, P4). Design choice: an in-memory store, enough for the harness;
  nothing is persisted.
  """

  use GenServer

  alias Orchestrator.Domain.Ledger

  def start_link(opts) do
    {name, opts} = Keyword.pop(opts, :name)
    GenServer.start_link(__MODULE__, opts, if(name, do: [name: name], else: []))
  end

  @doc "The ledger as it is now."
  def ledger(server), do: GenServer.call(server, :ledger)

  @doc "The provider this store's collections are paid through, `{module, handle}`."
  def provider(server), do: GenServer.call(server, :provider)

  @doc """
  Applies `fun` (a ledger function returning `{:ok, ledger}`, `{:ok, ledger, value}` or
  `{:error, reason}`) atomically. Returns `:ok`, `{:ok, value}` or `{:error, reason}`.
  """
  def transact(server, fun), do: GenServer.call(server, {:transact, fun})

  @doc "Reads something from the ledger without changing it."
  def read(server, fun), do: GenServer.call(server, {:read, fun})

  @impl true
  def init(opts) do
    {:ok,
     %{ledger: Keyword.get(opts, :ledger, Ledger.new()), provider: Keyword.get(opts, :provider)}}
  end

  @impl true
  def handle_call(:ledger, _from, s), do: {:reply, s.ledger, s}
  def handle_call(:provider, _from, s), do: {:reply, s.provider, s}
  def handle_call({:read, fun}, _from, s), do: {:reply, fun.(s.ledger), s}

  def handle_call({:transact, fun}, _from, s) do
    case fun.(s.ledger) do
      {:ok, %Ledger{} = l} -> {:reply, :ok, %{s | ledger: l}}
      {:ok, %Ledger{} = l, value} -> {:reply, {:ok, value}, %{s | ledger: l}}
      {:error, _} = e -> {:reply, e, s}
    end
  end
end
