defmodule Orchestrator.Test.Model do
  @moduledoc """
  Builders for the property tests: small ledgers, contract-shaped observations, attempts, and a
  mock-backed world (store + mock adapter). All data is synthetic; wallet addresses are those of
  the demo network's localhost names used by the fixtures.
  """

  import ExUnit.Assertions

  alias Orchestrator.Domain.{Collection, ContributionObligation, Ledger, PaymentAttempt}
  alias Orchestrator.Provider.Mock
  alias Orchestrator.Store

  @w_school "https://d6.localhost:26006/pay/dsusd"
  @w_teacher "https://d9.localhost:26009/pay/dsusd"
  @w_parent "https://d8.localhost:26008/pay/dsusd"
  @w_assoc "https://d7.localhost:26007/pay/xrp"
  @w_school_xrp "https://d6.localhost:26006/pay/xrp"
  @payer "https://d10.localhost:26010/pay/dsusd"

  @t0 ~U[2026-12-10 09:00:00Z]
  @d0 ~D[2026-12-10]

  def t0, do: @t0
  def d0, do: @d0
  def w_school, do: @w_school
  def w_teacher, do: @w_teacher
  def w_parent, do: @w_parent
  def w_assoc, do: @w_assoc
  def w_school_xrp, do: @w_school_xrp
  def payer, do: @payer
  def usd, do: %{code: "USD", scale: 9}
  def xrp, do: %{code: "XRP", scale: 9}

  @doc "A collector; its wallet's asset follows the address's last path segment (xrp or dsusd)."
  def collector(kind, wallet),
    do: %{
      id: "c-#{kind}",
      kind: kind,
      wallet_address: wallet,
      asset: if(String.ends_with?(wallet, "/xrp"), do: xrp(), else: usd())
    }

  @doc "A draft collection. Options: :collector, :legs, :asset, :options, :signup, :kind, :target."
  def collection(id, opts \\ []) do
    %Collection{
      id: id,
      kind: Keyword.get(opts, :kind, :trip),
      purpose: "Synthetic collection #{id}",
      asset: Keyword.get(opts, :asset, usd()),
      collector:
        if(opts[:legs],
          do: nil,
          else: Keyword.get(opts, :collector, collector(:school, @w_school))
        ),
      legs: opts[:legs],
      starts_with_signup_payment: Keyword.get(opts, :signup, false),
      schedule_options:
        Keyword.get(opts, :options, [%{id: "full", parts: [%{weight: 1, due: ~D[2026-12-16]}]}]),
      due_date: ~D[2026-12-16],
      target: opts[:target]
    }
  end

  @doc "A draft obligation with lines of the given amounts (or line maps)."
  def obligation(id, cid, lines, opts \\ []) do
    %ContributionObligation{
      id: id,
      collection_id: cid,
      family_id: "fam-" <> id,
      schedule_option: Keyword.get(opts, :option, "full"),
      lines:
        lines
        |> Enum.with_index(1)
        |> Enum.map(fn
          {%{} = l, _} ->
            Map.merge(%{label: "Line", participant: nil, shares: nil}, l)

          {amount, i} ->
            %{id: "#{id}-l#{i}", label: "Line", amount: amount, participant: nil, shares: nil}
        end)
    }
  end

  @doc """
  A ledger with one open collection `cid` (opts as `collection/2`) and issued obligations
  `[{oid, lines}]`.
  """
  def ledger(obligations, opts \\ []) do
    cid = Keyword.get(opts, :cid, "c1")
    l = add_collection(Keyword.get(opts, :ledger, Ledger.new()), collection(cid, opts))

    Enum.reduce(obligations, l, fn {oid, lines}, l ->
      add_obligation(l, obligation(oid, cid, lines, opts), Keyword.take(opts, [:accepted_on]))
    end)
  end

  def add_collection(l, %Collection{} = c) do
    l |> Ledger.put_collection(c) |> ok!() |> Ledger.open_collection(c.id, @t0) |> ok!()
  end

  def add_obligation(l, %ContributionObligation{} = o, issue_opts \\ []) do
    l |> Ledger.put_obligation(o) |> ok!() |> Ledger.issue(o.id, @d0, issue_opts) |> ok!()
  end

  def ok!({:ok, l}), do: l
  def ok!({:ok, l, _}), do: l
  def ok!(other), do: flunk("expected {:ok, ...}, got #{inspect(other)}")

  def time(%DateTime{} = t), do: Orchestrator.Provider.time(t)
  def amount(v, asset \\ usd()), do: Orchestrator.Provider.amount(v, asset)

  def url(wallet, aid) do
    u = URI.parse(wallet)
    "#{u.scheme}://#{u.host}:#{u.port}/incoming-payments/#{aid}"
  end

  @doc """
  A contract observation. Options: :wallet, :attempt_id, :incoming, :at, :created_at, :expires_at,
  :completion, :asset, :source.
  """
  def obs(url, status, received, opts \\ []) do
    at = Keyword.get(opts, :at, @t0)
    base = %{"url" => url, "status" => Atom.to_string(status), "observedAt" => time(at)}
    asset = Keyword.get(opts, :asset, usd())

    if status == :not_found do
      base
    else
      completion =
        if status == :completed,
          do: Keyword.get(opts, :completion, "reached_amount"),
          else: nil

      Map.merge(base, %{
        "walletAddress" => Keyword.get(opts, :wallet, @w_school),
        "attemptId" => opts[:attempt_id],
        "incomingAmount" => opts[:incoming] && amount(opts[:incoming], asset),
        "receivedAmount" => amount(received, asset),
        "completed" => status == :completed,
        "completion" => completion,
        "expiresAt" => time(Keyword.get(opts, :expires_at, DateTime.add(@t0, 86_400))),
        "createdAt" => time(Keyword.get(opts, :created_at, @t0)),
        "expiryBasis" => "provider_signal",
        "source" => Keyword.get(opts, :source, "read")
      })
    end
  end

  @doc "Reserves and creates an attempt as a successful create result would. Options: :leg, :at, :amount, :today, :expires_at."
  def create(l, oid, aid, opts \\ []) do
    {l, _a} = create_a(l, oid, aid, opts)
    l
  end

  def create_a(l, oid, aid, opts \\ []) do
    at = Keyword.get(opts, :at, @t0)

    attrs = %{
      id: aid,
      at: at,
      expires_at: Keyword.get(opts, :expires_at, DateTime.add(at, 86_400)),
      amount: Keyword.get(opts, :amount, :outstanding),
      today: Keyword.get(opts, :today, DateTime.to_date(at))
    }

    {:ok, l, %PaymentAttempt{} = a} = Ledger.reserve_attempt(l, oid, opts[:leg], attrs)

    created =
      obs(url(a.wallet_address, aid), :open, 0,
        wallet: a.wallet_address,
        attempt_id: aid,
        incoming: a.requested,
        created_at: at,
        at: at,
        source: "create"
      )

    l = l |> Ledger.record_creation_result(aid, {:ok, created}) |> ok!()
    {l, Map.fetch!(l.attempts, aid)}
  end

  @doc """
  Applies a read of attempt `aid`'s incoming payment showing `received` (cumulative). The status
  follows the contract's rules from the requested amount; `expired: true` makes a short payment
  expired, `closed: true` completed early.
  """
  def read(l, aid, received, opts \\ []) do
    a = Map.fetch!(l.attempts, aid)
    l |> Ledger.apply_observation(read_obs(a, received, opts)) |> ok!()
  end

  def read_obs(%PaymentAttempt{} = a, received, opts \\ []) do
    status =
      cond do
        received >= a.requested -> :completed
        opts[:closed] -> :completed
        opts[:expired] -> :expired
        received > 0 -> :receiving
        true -> :open
      end

    obs(a.url, status, received,
      wallet: a.wallet_address,
      attempt_id: a.id,
      incoming: a.requested,
      created_at: a.created_at,
      completion: if(received >= a.requested, do: "reached_amount", else: "closed_early"),
      at: Keyword.get(opts, :at, @t0)
    )
  end

  # --- mock-backed world ------------------------------------------------------------------------

  @doc "Starts a mock adapter and a store using it; returns `%{mock, store}`. Stops them with `stop/1`."
  def world(opts \\ []) do
    {:ok, mock} =
      Mock.start_link(
        clock: Keyword.get(opts, :clock, @t0),
        wallets: [
          {@w_school, "USD", 9},
          {@w_teacher, "USD", 9},
          {@w_parent, "USD", 9},
          {@w_assoc, "XRP", 9},
          {@w_school_xrp, "XRP", 9}
        ],
        payer_wallets: [@payer],
        list: Keyword.get(opts, :list, "own"),
        provider_time: Keyword.get(opts, :provider_time, true)
      )

    {:ok, store} =
      Store.start_link(
        provider: Mock.provider(mock),
        ledger: Keyword.get(opts, :ledger, Ledger.new())
      )

    %{mock: mock, store: store}
  end

  def stop(%{mock: m, store: s}) do
    GenServer.stop(s)
    GenServer.stop(m)
  end

  # --- coverage of the generators -------------------------------------------------------------

  @doc "Counts one case of kind `tag` in this test process (a property runs in its test's process)."
  def tally(tag), do: Process.put({:tally, tag}, Process.get({:tally, tag}, 0) + 1)

  @doc """
  Runs `fun` (a property) and asserts that its generated cases reached every kind in `tags` at
  least once, so that the property is not vacuous for any of them. Returns the counts.
  """
  def assert_reached(tags, fun) do
    for t <- tags, do: Process.delete({:tally, t})
    fun.()
    counts = Map.new(tags, &{&1, Process.get({:tally, &1}, 0)})
    missing = for {t, 0} <- counts, do: t
    assert missing == [], "generated cases never reached #{inspect(missing)}: #{inspect(counts)}"
    counts
  end

  @doc """
  Runs `fun` with the planted fault on; passes only if an assertion of `fun` fails. A crash (a
  missing key, a failed match) does not count: a test that dies for another reason has not shown
  that it checks the property. StreamData reports a failed assertion in a property as an
  `ExUnit.AssertionError` and anything else as an `ExUnitProperties.Error`.
  """
  def assert_fault_caught(fault, fun) do
    outcome =
      Orchestrator.PlantedFault.with_fault(fault, fn ->
        try do
          fun.()
          :held
        rescue
          e in ExUnit.AssertionError -> {:caught, e}
          e -> {:crashed, e}
        end
      end)

    case outcome do
      :held ->
        flunk("planted fault #{inspect(fault)} survived its property test")

      {:crashed, e} ->
        flunk(
          "planted fault #{inspect(fault)} made its test crash, not fail an assertion: " <>
            String.slice(Exception.message(e), 0, 600)
        )

      {:caught, _} ->
        :ok
    end
  end
end
