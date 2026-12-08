defmodule Orchestrator.Domain.Ledger do
  @moduledoc """
  The orchestrator's whole state and every act on it, as pure functions
  (`notes/money-rules.md`). `Orchestrator.Store` holds one ledger in a process and applies these
  functions one at a time, which is what makes each of them atomic.

  Every function returns `{:ok, ledger}`, `{:ok, ledger, value}` or `{:error, reason}`.

  Nothing here stores a total: `Orchestrator.Domain.Totals` computes them from the ledger.
  """

  import Orchestrator.PlantedFault

  alias Orchestrator.Domain.{
    Collection,
    ContributionObligation,
    Observation,
    PaymentAttempt,
    Schedule,
    SettlementRecord,
    Totals
  }

  defstruct collections: %{},
            obligations: %{},
            attempts: %{},
            receipts: %{},
            log: [],
            reminders: []

  @retention_seconds 7 * 24 * 3600

  def new, do: %__MODULE__{}

  defp log(l, entry), do: %{l | log: [entry | l.log]}

  @doc "The log, oldest entry first: anomalies, late receipts, refusals worth seeing."
  def log_entries(l), do: Enum.reverse(l.log)

  # ---------------------------------------------------------------------------------------------
  # Collections (§2)

  @doc "Adds a collection as it is (seeding). An open or closed one gets its wallets snapshotted."
  def put_collection(l, %Collection{} = c) do
    c =
      if c.state in [:open, :closed] and c.opened_wallets == nil,
        do: %{c | opened_wallets: Collection.current_wallets(c)},
        else: c

    with :ok <- if(c.state == :draft, do: :ok, else: legs_share_asset(c)),
         do: {:ok, %{l | collections: Map.put(l.collections, c.id, c)}}
  end

  # Owner decision (8 Dec): a split's legs share one asset, the collection's. A split with a leg
  # whose collector wallet is known to be in another asset or scale is refused (when it opens, or
  # when it is seeded already open). A collector whose wallet asset is not known passes here; an
  # observation in another asset is still never counted (§1).
  defp legs_share_asset(%Collection{legs: nil}), do: :ok

  defp legs_share_asset(%Collection{legs: legs, asset: asset}) do
    case Enum.find(legs, &(leg_asset(&1) not in [nil, asset])) do
      nil -> :ok
      leg -> {:error, {:leg_asset_differs, leg.id}}
    end
  end

  defp leg_asset(%{collector: %{asset: a}}), do: a
  defp leg_asset(_), do: nil

  @doc "draft → open. The settings become immutable; the collector wallets are fixed (P14)."
  def open_collection(l, cid, at) do
    with {:ok, c} <- fetch(l.collections, cid, :collection_not_found),
         :ok <- expect(c.state == :draft, {:collection_not_draft, c.state}),
         wallets = Collection.current_wallets(c),
         :ok <- expect(Enum.all?(Map.values(wallets)), :collector_missing),
         :ok <- legs_share_asset(c) do
      c = %{c | state: :open, opened_wallets: wallets, opened_at: at}
      {:ok, %{l | collections: Map.put(l.collections, cid, c)}}
    end
  end

  @doc "open → closed. Only closing stops new attempts; reconciliation continues (§2)."
  def close_collection(l, cid, at) do
    with {:ok, c} <- fetch(l.collections, cid, :collection_not_found),
         :ok <- expect(c.state == :open, {:collection_not_open, c.state}) do
      {:ok, %{l | collections: Map.put(l.collections, cid, %{c | state: :closed, closed_at: at})}}
    end
  end

  @doc """
  Sets the collector of a draft collection (of one leg, in a split). Once open the collector is
  fixed: a change means closing this collection and opening another (§2, P14).
  """
  def set_collector(l, cid, leg, collector) do
    with {:ok, c} <- fetch(l.collections, cid, :collection_not_found),
         :ok <-
           (planted :p14_collector_change_after_open do
              :ok
            else
              expect(c.state == :draft, {:collection_not_draft, c.state})
            end) do
      c =
        case c.legs do
          nil ->
            %{c | collector: collector}

          legs ->
            %{
              c
              | legs:
                  Enum.map(legs, &if(&1.id == leg, do: %{&1 | collector: collector}, else: &1))
            }
        end

      c =
        planted :p14_collector_change_after_open do
          if c.state == :draft, do: c, else: %{c | opened_wallets: Collection.current_wallets(c)}
        else
          c
        end

      {:ok, %{l | collections: Map.put(l.collections, cid, c)}}
    end
  end

  # ---------------------------------------------------------------------------------------------
  # Obligations (§3)

  def put_obligation(l, %ContributionObligation{} = o),
    do: {:ok, %{l | obligations: Map.put(l.obligations, o.id, o)}}

  @doc "Changes the lines of a draft obligation. After issue only a waiver or an adjustment may (P17)."
  def edit_lines(l, oid, lines) do
    with {:ok, o} <- fetch(l.obligations, oid, :obligation_not_found),
         :ok <-
           (planted :p17_edit_after_issue do
              :ok
            else
              expect(o.state == :draft, :obligation_issued)
            end) do
      {:ok, put_o(l, %{o | lines: lines})}
    end
  end

  @doc """
  draft → open: the organiser issues the obligation, or the family accepts an offered schedule.
  The schedule follows from the chosen option, the owed amount and the acceptance date (P10).
  Options: `:schedule_option` (default the obligation's), `:accepted_on` (default `on`).
  """
  def issue(l, oid, %Date{} = on, opts \\ []) do
    with {:ok, o} <- fetch(l.obligations, oid, :obligation_not_found),
         :ok <- expect(o.state == :draft, {:obligation_not_draft, o.state}),
         c = Map.fetch!(l.collections, o.collection_id),
         # Owner decision (8 Dec), Q11: a closed collection takes no new obligations.
         :ok <- expect(c.state != :closed, :collection_closed),
         :ok <- expect(c.state == :open, {:collection_not_open, c.state}),
         :ok <- valid_lines(c, o.lines),
         # Owner decision (8 Dec): an obligation with nothing owed is not issued.
         :ok <- expect(Totals.owed(l, o) > 0, :nothing_owed),
         option_id = Keyword.get(opts, :schedule_option, o.schedule_option),
         {:ok, option} <- fetch_option(c, option_id) do
      accepted_on = Keyword.get(opts, :accepted_on, on)
      o = %{o | schedule_option: option_id, issued_on: on, accepted_on: accepted_on}
      owed = Totals.owed(l, o)
      schedule = Schedule.build(option.parts, owed, c.starts_with_signup_payment, accepted_on)
      {:ok, put_o(l, %{o | state: :open, schedule: schedule})}
    end
  end

  # Every amount is an integer count of the asset's smallest unit (§1), never negative; in a split
  # every line names a share for each leg and the shares sum to the line's amount (§5, P11).
  defp valid_lines(c, lines) do
    Enum.reduce_while(lines, :ok, fn line, :ok ->
      cond do
        not (is_integer(line.amount) and line.amount >= 0) ->
          {:halt, {:error, {:invalid_amount, line.id}}}

        Collection.split?(c) and
            not (is_map(line.shares) and
                   Enum.sort(Map.keys(line.shares)) == Enum.sort(Collection.leg_ids(c)) and
                   Enum.all?(Map.values(line.shares), &(is_integer(&1) and &1 >= 0)) and
                     Enum.sum(Map.values(line.shares)) == line.amount) ->
          {:halt, {:error, {:shares_do_not_sum, line.id}}}

        not Collection.split?(c) and line.shares != nil ->
          {:halt, {:error, {:shares_outside_split, line.id}}}

        true ->
          {:cont, :ok}
      end
    end)
  end

  defp fetch_option(c, id) do
    case Enum.find(c.schedule_options, &(&1.id == id)) do
      nil -> {:error, {:schedule_option_not_found, id}}
      opt -> {:ok, opt}
    end
  end

  @doc "draft → gone: nothing was owed, nothing was received."
  def discard(l, oid) do
    with {:ok, o} <- fetch(l.obligations, oid, :obligation_not_found),
         :ok <- expect(o.state == :draft, {:obligation_not_draft, o.state}),
         :ok <- expect(attempts_of(l, oid) == [], :obligation_has_attempts) do
      {:ok, %{l | obligations: Map.delete(l.obligations, oid)}}
    end
  end

  @doc """
  open → cancelled. Receipts already applied stay applied; scheduled amounts due after `on` never
  fall due. Owner decision (8 Dec), Q5: an obligation may be cancelled while an attempt is active;
  the attempt runs to its end and any receipt applies.
  """
  def cancel(l, oid, %Date{} = on) do
    with {:ok, o} <- fetch(l.obligations, oid, :obligation_not_found),
         :ok <- expect(o.state == :open, {:obligation_not_open, o.state}) do
      {:ok, put_o(l, %{o | state: :cancelled, cancelled_on: on})}
    end
  end

  @doc """
  Records a waiver: a dated reduction of what is owed, never a receipt (§3, P13). Owner decision
  (8 Dec), Q6: one that would make owed(O, L) negative is refused (`:owed_below_zero`).
  """
  def add_waiver(l, oid, %{id: _, amount: amount, on: _} = w)
      when is_integer(amount) and amount > 0 do
    w = Map.merge(%{leg: nil, withdrawn_on: nil}, w)

    with {:ok, o} <- fetch(l.obligations, oid, :obligation_not_found),
         :ok <- expect(o.state in [:open, :cancelled], {:obligation_not_issued, o.state}),
         :ok <- valid_leg(l, o, w.leg),
         :ok <- expect(not Enum.any?(o.waivers, &(&1.id == w.id)), :waiver_id_taken),
         :ok <-
           expect(
             Totals.owed(l, o, w.leg) - amount >= 0,
             :owed_below_zero
           ) do
      {:ok, put_o(l, %{o | waivers: o.waivers ++ [w]})}
    end
  end

  @doc "Withdraws a waiver; owed goes back up, received is untouched (P13)."
  def withdraw_waiver(l, oid, wid, %Date{} = on) do
    with {:ok, o} <- fetch(l.obligations, oid, :obligation_not_found),
         true <-
           Enum.any?(o.waivers, &(&1.id == wid and &1.withdrawn_on == nil)) ||
             {:error, :waiver_not_found} do
      ws = Enum.map(o.waivers, &if(&1.id == wid, do: %{&1 | withdrawn_on: on}, else: &1))
      {:ok, put_o(l, %{o | waivers: ws})}
    end
  end

  @doc "Records a dated adjustment (a signed correction of a line) on an issued obligation (P17)."
  def add_adjustment(l, oid, %{id: _, amount: amount, on: _} = a) when is_integer(amount) do
    a = Map.merge(%{leg: nil, line_id: nil, note: nil}, a)

    with {:ok, o} <- fetch(l.obligations, oid, :obligation_not_found),
         :ok <- expect(o.state in [:open, :cancelled], {:obligation_not_issued, o.state}),
         :ok <- valid_leg(l, o, a.leg),
         :ok <-
           expect(
             Totals.owed(l, o, a.leg) + amount >= 0,
             :owed_below_zero
           ) do
      {:ok, put_o(l, %{o | adjustments: o.adjustments ++ [a]})}
    end
  end

  defp put_o(l, o), do: %{l | obligations: Map.put(l.obligations, o.id, o)}

  defp valid_leg(l, o, leg) do
    c = Map.fetch!(l.collections, o.collection_id)
    expect(leg in Collection.leg_ids(c), {:unknown_leg, leg})
  end

  # ---------------------------------------------------------------------------------------------
  # Attempts (§4)

  def attempts_of(l, oid),
    do: l.attempts |> Map.values() |> Enum.filter(&(&1.obligation_id == oid))

  @doc "The active attempt of (obligation, leg), if any."
  def active_attempt(l, oid, leg) do
    l.attempts
    |> Map.values()
    |> Enum.find(&(&1.obligation_id == oid and &1.leg == leg and PaymentAttempt.active?(&1)))
  end

  @doc """
  Records a new attempt in `created`, before any incoming payment exists (P5). The check that no
  other attempt of (obligation, leg) is active and the insert are one step (P4): the store applies
  this function atomically.

  `attrs`: `:id`, `:at` (DateTime), `:expires_at`, `:by` (diagnostic), `:amount` (`:outstanding`,
  the default, or `:due_now`), `:today` (Date, default the date of `:at`).

  Refusals: `:collection_closed`, `{:collection_not_open, state}`, `{:obligation_not_open, state}`,
  `{:active_attempt, id, url}` (names the active attempt, so a second guardian can pay it),
  `:nothing_due`, `:attempt_id_taken`. A due date blocks nothing (P8).
  """
  def reserve_attempt(l, oid, leg, attrs) do
    with {:ok, o, c} <- attempt_preconditions(l, oid, leg),
         :ok <- no_active_attempt(l, oid, leg) do
      insert_attempt(l, o, c, leg, attrs)
    end
  end

  if Orchestrator.PlantedFault.enabled?() do
    @doc false
    # Test-only: the insert half of the P4 planted fault (check and insert as two store steps).
    def insert_attempt_unchecked(l, oid, leg, attrs) do
      with {:ok, o, c} <- attempt_preconditions(l, oid, leg),
           do: insert_attempt(l, o, c, leg, attrs)
    end
  end

  defp attempt_preconditions(l, oid, leg) do
    with {:ok, o} <- fetch(l.obligations, oid, :obligation_not_found),
         c = Map.fetch!(l.collections, o.collection_id),
         :ok <- expect(c.state != :closed, :collection_closed),
         :ok <- expect(c.state == :open, {:collection_not_open, c.state}),
         # Owner decision (8 Dec), Q4: a cancelled obligation accepts attempts for what is due.
         :ok <- expect(o.state in [:open, :cancelled], {:obligation_not_open, o.state}),
         :ok <- valid_leg(l, o, leg) do
      {:ok, o, c}
    end
  end

  defp no_active_attempt(l, oid, leg) do
    case active_attempt(l, oid, leg) do
      nil -> :ok
      a -> {:error, {:active_attempt, a.id, a.url}}
    end
  end

  defp insert_attempt(l, o, c, leg, attrs) do
    at = Map.fetch!(attrs, :at)
    today = Map.get(attrs, :today, utc_date(at))
    id = Map.fetch!(attrs, :id)

    with :ok <- expect(not Map.has_key?(l.attempts, id), :attempt_id_taken),
         :ok <-
           (planted :p8_refuse_when_overdue do
              expect(Totals.due_now(l, o, today) == 0, :overdue)
            else
              :ok
            end),
         {:ok, requested} <-
           requested_amount(l, o, leg, Map.get(attrs, :amount, :outstanding), today) do
      a = %PaymentAttempt{
        id: id,
        obligation_id: o.id,
        collection_id: c.id,
        leg: leg,
        requested: requested,
        wallet_address: Collection.wallet_of_record(c, leg),
        expires_at: Map.get(attrs, :expires_at),
        created_at: at,
        by: Map.get(attrs, :by)
      }

      {:ok, %{l | attempts: Map.put(l.attempts, id, a)}, a}
    end
  end

  @doc """
  The requested amount (§4, P15): outstanding(O, L) at creation, or due now(O) when the payer
  chooses to pay only what is due; never more than outstanding.
  """
  def requested_amount(l, o, leg, choice, today) do
    outstanding = Totals.outstanding(l, o, leg)

    amount =
      cond do
        # Owner decision (8 Dec), Q7: paying only what is due now is offered outside splits only.
        choice == :due_now and leg != nil ->
          {:error, :due_now_outside_splits_only}

        # Owner decision (8 Dec), Q4: a cancelled obligation is paid only for what is already due
        # (scheduled amounts due after the cancellation never fall due). Owner decision (8 Dec):
        # in a split each leg does the same, independently, from the leg's own schedule.
        o.state == :cancelled ->
          min(Totals.due_now(l, o, leg, today), outstanding)

        choice == :outstanding ->
          planted :p15_request_owed do
            Totals.owed(l, o, leg)
          else
            outstanding
          end

        choice == :due_now ->
          min(Totals.due_now(l, o, today), outstanding)
      end

    case amount do
      {:error, _} = e -> e
      n when n > 0 -> {:ok, n}
      _ -> {:error, :nothing_due}
    end
  end

  @doc """
  Applies the answer to `createReceivingRequest` (adapter contract §5.1):

  - `{:ok, observation}` → `created → open`, the URL stored on the attempt;
  - `{:error, %{"outcome" => "none"}}` → `created → failed` (creation refused);
  - `{:error, %{"outcome" => "unknown"}}` → stays `created` until a list resolves it (P22).
  """
  def record_creation_result(l, aid, result) do
    with {:ok, a} <- fetch(l.attempts, aid, :attempt_not_found),
         :ok <-
           expect(
             a.state == :created and a.creation == :pending,
             {:creation_already_recorded, a.state}
           ) do
      case result do
        {:ok, obs} ->
          obs = Observation.from_contract(obs)

          with {:ok, l} <- bind_url(l, a, obs.url) do
            apply_observation(l, obs)
          end

        {:error, %{"outcome" => "none"} = e} ->
          a = %{a | state: :failed, creation: :refused, ended_at: a.created_at}
          {:ok, l |> put_a(a) |> log({:creation_refused, aid, e["code"]})}

        {:error, %{"outcome" => "unknown"} = e} ->
          {:ok,
           l
           |> put_a(%{a | creation: :unknown})
           |> log({:creation_outcome_unknown, aid, e["code"]})}
      end
    end
  end

  defp bind_url(l, a, url) do
    case Enum.find(Map.values(l.attempts), &(&1.url == url)) do
      nil -> {:ok, put_a(l, %{a | url: url, state: :open, creation: :ok})}
      other -> {:error, {:url_held_by, other.id}}
    end
  end

  defp put_a(l, a), do: %{l | attempts: Map.put(l.attempts, a.id, a)}

  @doc """
  Resolves a `created` attempt whose creation outcome is unknown, from a list of the collector's
  incoming payments filtered by the attempt's identifier (adapter contract §5.3, `money-rules.md`
  §4 and P22).

  `list_taken_at` is the time the list was taken by the provider's clock: the list result's
  `providerTime` (adapter contract §5.3), or `nil` when the provider gave none. With one item or
  more, the newest is the attempt's (`created → open`) and any others become unmatched receipts.
  With none, the attempt ends `failed` only if the list was taken after its requested expiry and
  less than seven days after it by the provider's clock; otherwise, and always when that time is
  unknown, it stays `created` (and active).
  """
  def resolve_lost_creation(l, aid, items, list_taken_at) do
    with {:ok, a} <- fetch(l.attempts, aid, :attempt_not_found),
         :ok <- expect(a.state == :created and a.creation == :unknown, :not_awaiting_resolution) do
      mine =
        items
        |> Enum.map(&Observation.from_contract/1)
        |> Enum.filter(&(&1.attempt_id == aid and &1.status != :not_found))
        |> Enum.sort_by(& &1.created_at, {:desc, DateTime})

      case mine do
        [] ->
          fail? =
            planted :p22_any_empty_list_fails do
              true
            else
              match?(%DateTime{}, list_taken_at) and
                DateTime.compare(list_taken_at, a.expires_at) == :gt and
                DateTime.diff(list_taken_at, a.expires_at) < @retention_seconds
            end

          if fail? do
            a = %{a | state: :failed, creation: :refused, ended_at: list_taken_at}
            {:ok, l |> put_a(a) |> log({:lost_creation_not_found, aid, list_taken_at})}
          else
            {:ok, log(l, {:lost_creation_unresolved, aid, list_taken_at})}
          end

        [newest | others] ->
          with {:ok, l} <- bind_url(l, a, newest.url),
               {:ok, l} <- apply_observation(l, newest) do
            Enum.reduce_while(others, {:ok, l}, fn o, {:ok, l} ->
              case apply_observation(l, o) do
                {:ok, l} -> {:cont, {:ok, l}}
                err -> {:halt, err}
              end
            end)
          end
      end
    end
  end

  # ---------------------------------------------------------------------------------------------
  # Reconciliation (§4)

  @doc """
  Applies one observation, from any source (a create, read, list or close result, or an observed
  event), the same way every time:

  - the receipt for the observation's URL is created or *set* to the cumulative amount read, never
    added to, and never lowered (P1, P2, P21);
  - a receipt counts for a collection only on its collector wallet of record (P9);
  - an active attempt moves by the observation's status; a terminal attempt never moves, but its
    receipt still updates (P6);
  - an incoming payment on a collector wallet that no attempt claims is an unmatched receipt (P19).
  """
  def apply_observation(l, obs) do
    obs = Observation.from_contract(obs)

    case find_attempt(l, obs) do
      nil -> apply_unclaimed(l, obs)
      a -> apply_to_attempt(l, a, obs)
    end
  end

  # Amounts of another asset or scale are never added to a collection's (§1 Money): an
  # observation whose asset is not the collection's is logged and changes nothing.
  defp asset_ok?(l, cid, %Observation{asset: obs_asset}) do
    case {obs_asset, cid && Map.get(l.collections, cid)} do
      {nil, _} -> true
      {_, nil} -> true
      {a, c} -> a == %{code: c.asset.code, scale: c.asset.scale}
    end
  end

  defp find_attempt(l, %Observation{} = obs) do
    planted :p9_match_by_amount_and_time do
      l.attempts
      |> Map.values()
      |> Enum.sort_by(& &1.id)
      |> Enum.find(fn a ->
        a.requested == obs.incoming and a.created_at != nil and obs.created_at != nil and
          abs(DateTime.diff(a.created_at, obs.created_at)) <= 3600
      end)
    else
      obs.url && Enum.find(Map.values(l.attempts), &(&1.url == obs.url))
    end
  end

  defp apply_unclaimed(l, obs) do
    lost = obs.attempt_id && Map.get(l.attempts, obs.attempt_id)

    cond do
      lost && lost.state == :created && lost.creation == :unknown && lost.url == nil &&
        obs.status != :not_found && obs.wallet_address == lost.wallet_address ->
        with {:ok, l} <- bind_url(l, lost, obs.url) do
          apply_to_attempt(l, Map.fetch!(l.attempts, lost.id), obs)
        end

      obs.status == :not_found ->
        {:ok, log(l, {:not_found_unclaimed, obs.url})}

      (obs.received || 0) == 0 ->
        {:ok, l}

      true ->
        case collections_for_wallet(l, obs.wallet_address) do
          [] ->
            {:ok, log(l, {:foreign_wallet, obs.url, obs.wallet_address})}

          [{c, leg}] ->
            planted :p19_drop_unmatched do
              _ = {c, leg}
              {:ok, log(l, {:dropped_unmatched, obs.url})}
            else
              if asset_ok?(l, c.id, obs),
                do:
                  {:ok,
                   upsert_receipt(
                     l,
                     obs,
                     %{collection_id: c.id, leg: leg, attempt_id: nil},
                     false
                   )},
                else: {:ok, log(l, {:asset_mismatch, obs.url, obs.asset})}
            end

          [_, _ | _] ->
            # Owner decision (8 Dec), Q8: on a wallet shared by several collections an unmatched
            # receipt is held on the wallet, in no collection's totals, until the organiser
            # assigns it to one.
            {:ok, upsert_receipt(l, obs, %{collection_id: nil, leg: nil, attempt_id: nil}, false)}
        end
    end
  end

  defp collections_for_wallet(l, address) do
    for c <- Map.values(l.collections),
        c.state in [:open, :closed],
        leg <- [Collection.leg_for_wallet(c, address)],
        leg != :none,
        do: {c, leg}
  end

  defp apply_to_attempt(l, a, obs) do
    planted :p6_skip_terminal do
      if PaymentAttempt.terminal?(a), do: {:ok, l}, else: apply_to_attempt!(l, a, obs)
    else
      apply_to_attempt!(l, a, obs)
    end
  end

  defp apply_to_attempt!(l, a, obs) do
    cond do
      obs.status != :not_found and obs.wallet_address != nil and
          obs.wallet_address != a.wallet_address ->
        {:ok, log(l, {:wallet_mismatch, obs.url, a.id, obs.wallet_address})}

      not asset_ok?(l, a.collection_id, obs) ->
        {:ok, log(l, {:asset_mismatch, obs.url, a.id, obs.asset})}

      true ->
        l =
          if obs.status == :not_found,
            do: l,
            else:
              upsert_receipt(
                l,
                obs,
                %{collection_id: a.collection_id, leg: a.leg, attempt_id: a.id},
                PaymentAttempt.terminal?(a)
              )

        l = after_receipt(l, a, obs)
        {:ok, transition(l, Map.fetch!(l.attempts, a.id), obs)}
    end
  end

  # Planted-fault hooks only (P3, P16); in the application this is the identity.
  defp after_receipt(l, a, obs) do
    l =
      planted :p3_paid_on_any_receipt do
        if (obs.received || 0) > 0,
          do: put_o(l, %{Map.fetch!(l.obligations, a.obligation_id) | state: :paid}),
          else: l
      else
        l
      end

    l =
      planted :p12_close_at_target do
        c = Map.fetch!(l.collections, a.collection_id)

        if c.state == :open and c.target != nil and
             Totals.progress(l, c.id) >= c.target,
           do: %{l | collections: Map.put(l.collections, c.id, %{c | state: :closed})},
           else: l
      else
        l
      end

    planted :p16_cache_applied do
      o = Map.fetch!(l.obligations, a.obligation_id)

      if (obs.received || 0) > 0 and not apply(Map, :has_key?, [o, :cached_applied]) do
        cache = Map.new(Totals.legs(l, o), &{&1, Totals.applied(l, o, &1)})
        put_o(l, apply(Map, :put, [o, :cached_applied, cache]))
      else
        l
      end
    else
      _ = {a, obs}
      l
    end
  end

  defp upsert_receipt(l, obs, owner, terminal?) do
    key =
      planted :p2_key_by_url_and_time do
        {obs.url, obs.observed_at}
      else
        obs.url
      end

    read = obs.received || 0

    case Map.get(l.receipts, key) do
      nil when read > 0 ->
        r =
          struct!(
            SettlementRecord,
            Map.merge(owner, %{
              url: obs.url,
              wallet_address: obs.wallet_address,
              asset: obs.asset,
              amount: read,
              first_seen_at: obs.observed_at,
              last_read_at: obs.observed_at,
              late: terminal?
            })
          )

        l = %{l | receipts: Map.put(l.receipts, key, r)}
        if terminal?, do: log(l, {:late_receipt, obs.url, owner.attempt_id, read}), else: l

      nil ->
        l

      %SettlementRecord{} = r when read < r.amount ->
        planted :p21_replace_with_any_value do
          %{l | receipts: Map.put(l.receipts, key, %{r | amount: read})}
        else
          log(l, {:lower_read_ignored, obs.url, r.amount, read})
        end

      %SettlementRecord{} = r ->
        amount =
          planted :p1_add_instead_of_set do
            r.amount + read
          else
            read
          end

        late? = terminal? and amount > r.amount
        r = %{r | amount: amount, last_read_at: obs.observed_at, late: r.late or late?}
        l = %{l | receipts: Map.put(l.receipts, key, r)}
        if late?, do: log(l, {:late_receipt, obs.url, owner.attempt_id, amount}), else: l
    end
  end

  # The attempt state machine (§4). Only active attempts with an incoming payment move.
  defp transition(l, %PaymentAttempt{url: nil} = _a, _obs), do: l

  defp transition(l, a, obs) do
    if PaymentAttempt.active?(a) do
      received = (Map.get(l.receipts, a.url) || %{amount: 0}).amount
      received = max(received, obs.received || 0)

      next =
        cond do
          obs.status == :not_found -> :expired
          obs.status == :completed -> :complete
          received >= a.requested -> :complete
          obs.status == :expired -> :expired
          received > 0 -> :receiving
          true -> a.state
        end

      cond do
        next == a.state ->
          l

        next == :expired ->
          planted :p5_delete_on_expiry do
            %{l | attempts: Map.delete(l.attempts, a.id)}
          else
            put_a(l, %{a | state: :expired, ended_at: obs.observed_at})
          end

        next == :complete ->
          put_a(l, %{a | state: :complete, ended_at: obs.observed_at})

        true ->
          put_a(l, %{a | state: next})
      end
    else
      l
    end
  end

  # ---------------------------------------------------------------------------------------------
  # Payer-side signals and `open → failed` (adapter contract §9)

  @doc """
  Records a payer-side signal that permits ending an `open` attempt as failed: `:denied`,
  `:lapsed`, `:cancelled` (only if the orchestrator did not ask for the cancellation) or
  `:definite_failure`. It moves nothing by itself.
  """
  def record_payer_signal(l, aid, signal, %DateTime{} = at)
      when signal in [:denied, :lapsed, :cancelled, :definite_failure] do
    with {:ok, a} <- fetch(l.attempts, aid, :attempt_not_found) do
      cond do
        signal == :cancelled and a.cancel_requested ->
          {:ok, l}

        a.state == :open and a.failure_permission == nil ->
          {:ok, put_a(l, %{a | failure_permission: %{signal: signal, at: at}})}

        true ->
          {:ok, log(l, {:payer_signal_ignored, aid, signal, a.state})}
      end
    end
  end

  @doc """
  Ends an `open` attempt as `failed`, the orchestrator's choice, permitted only by a recorded payer
  signal **and** a fresh observation with status `open` taken after it. The observation is applied
  in every case; if it shows `receiving` or `completed`, that transition applies instead. Returns
  `{:ok, ledger, :failed}` or `{:ok, ledger, {:not_failed, reason}}`.
  """
  def fail_attempt(l, aid, obs) do
    obs = Observation.from_contract(obs)

    with {:ok, a} <- fetch(l.attempts, aid, :attempt_not_found),
         :ok <- expect(obs.url == a.url, :observation_of_another_request),
         {:ok, l} <- apply_observation(l, obs) do
      a = Map.fetch!(l.attempts, aid)
      p = a.failure_permission

      reason =
        cond do
          a.state != :open -> {:state, a.state}
          p == nil -> :no_payer_signal
          obs.status != :open -> {:status, obs.status}
          DateTime.compare(obs.observed_at, p.at) == :lt -> :observation_older_than_signal
          true -> nil
        end

      if reason do
        {:ok, l, {:not_failed, reason}}
      else
        {:ok, put_a(l, %{a | state: :failed, ended_at: obs.observed_at}), :failed}
      end
    end
  end

  def note_authorisation(l, aid, auth_id) do
    with {:ok, a} <- fetch(l.attempts, aid, :attempt_not_found),
         do: {:ok, put_a(l, %{a | authorisation_id: auth_id})}
  end

  def note_cancel_requested(l, aid) do
    with {:ok, a} <- fetch(l.attempts, aid, :attempt_not_found),
         do: {:ok, put_a(l, %{a | cancel_requested: true})}
  end

  # ---------------------------------------------------------------------------------------------
  # Matching unmatched receipts by hand (§4)

  @doc "Matches an unmatched receipt to an obligation (and leg) of its collection: a dated act."
  def match_receipt(l, url, oid, leg, %Date{} = on) do
    with {:ok, r} <- fetch(l.receipts, url, :receipt_not_found),
         :ok <- expect(r.attempt_id == nil and r.matched_to == nil, :receipt_not_unmatched),
         :ok <- expect(r.collection_id != nil, :receipt_held_on_wallet),
         {:ok, o} <- fetch(l.obligations, oid, :obligation_not_found),
         :ok <- expect(o.collection_id == r.collection_id, :other_collection),
         :ok <- expect(leg == r.leg, :other_leg) do
      r = %{r | matched_to: %{obligation_id: oid, leg: leg, on: on}}
      {:ok, l |> Map.update!(:receipts, &Map.put(&1, url, r)) |> log({:matched, url, oid, on})}
    end
  end

  @doc """
  Assigns a receipt held on a shared wallet to one collection whose collector wallet of record it
  is on (owner decision, 8 Dec, Q8): a dated, reversible act, like matching. After it the receipt
  is an unmatched receipt of that collection, which the organiser may then match to an obligation.
  """
  def assign_receipt(l, url, cid, %Date{} = on) do
    with {:ok, r} <- fetch(l.receipts, url, :receipt_not_found),
         :ok <- expect(r.attempt_id == nil and r.collection_id == nil, :receipt_not_held),
         {:ok, c} <- fetch(l.collections, cid, :collection_not_found),
         leg = Collection.leg_for_wallet(c, r.wallet_address),
         :ok <- expect(c.state in [:open, :closed] and leg != :none, :other_wallet),
         :ok <- expect(asset_ok?(l, cid, %Observation{asset: r.asset}), :other_asset) do
      r = %{r | collection_id: cid, leg: leg, assigned: %{collection_id: cid, on: on}}
      {:ok, l |> Map.update!(:receipts, &Map.put(&1, url, r)) |> log({:assigned, url, cid, on})}
    end
  end

  @doc "Reverses an assignment: the receipt is held on its wallet again. A matched one is unmatched first."
  def unassign_receipt(l, url, %Date{} = on) do
    with {:ok, r} <- fetch(l.receipts, url, :receipt_not_found),
         :ok <- expect(r.assigned != nil, :receipt_not_assigned),
         :ok <- expect(r.matched_to == nil, :receipt_matched) do
      {:ok,
       l
       |> Map.update!(
         :receipts,
         &Map.put(&1, url, %{r | collection_id: nil, leg: nil, assigned: nil})
       )
       |> log({:unassigned, url, r.assigned.collection_id, on})}
    end
  end

  @doc "Reverses a match: the receipt is unmatched again."
  def unmatch_receipt(l, url, %Date{} = on) do
    with {:ok, r} <- fetch(l.receipts, url, :receipt_not_found),
         :ok <- expect(r.matched_to != nil, :receipt_not_matched) do
      {:ok,
       l
       |> Map.update!(:receipts, &Map.put(&1, url, %{r | matched_to: nil}))
       |> log({:unmatched, url, r.matched_to.obligation_id, on})}
    end
  end

  # ---------------------------------------------------------------------------------------------
  # Reminders (§3, P20)

  @doc "A reminder may go to an obligation that is open, overdue, has no active attempt, in an open collection."
  def reminder_eligible?(l, oid, %Date{} = today) do
    case Map.get(l.obligations, oid) do
      nil ->
        false

      o ->
        c = Map.fetch!(l.collections, o.collection_id)

        c.state == :open and Totals.state(l, o) == :open and Totals.due_now(l, o, today) > 0 and
          Enum.all?(attempts_of(l, oid), &(not PaymentAttempt.active?(&1)))
    end
  end

  def reminder_list(l, cid, today) do
    for o <- Totals.obligations_of(l, cid), reminder_eligible?(l, o.id, today), do: o.id
  end

  @doc """
  Records a reminder as sent. Eligibility is checked again in the same store step, so nothing
  can start between the check and the record (P20).
  """
  def record_reminder(l, oid, %Date{} = today, %DateTime{} = at) do
    with :ok <-
           (planted :p20_send_from_shown_list do
              :ok
            else
              expect(reminder_eligible?(l, oid, today), :not_eligible)
            end),
         do: {:ok, %{l | reminders: l.reminders ++ [%{obligation_id: oid, at: at}]}}
  end

  # ---------------------------------------------------------------------------------------------

  defp fetch(map, key, err) do
    case Map.fetch(map, key) do
      {:ok, v} -> {:ok, v}
      :error -> {:error, err}
    end
  end

  @doc """
  The calendar day of `at` in UTC: "today" for due dates is the UTC date (owner decision, 8 Dec),
  whatever the offset `at` carries.
  """
  def utc_date(%DateTime{} = at), do: at |> DateTime.shift_zone!("Etc/UTC") |> DateTime.to_date()

  defp expect(true, _), do: :ok
  defp expect(false, err), do: {:error, err}
end
