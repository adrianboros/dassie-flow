defmodule Orchestrator.AdapterSchemaTest do
  @moduledoc """
  The mock adapter's messages (requests, results, errors, events) validate against
  `notes/adapter-contract.schema.json`, with JSV (JSON Schema draft 2020-12, formats asserted).
  The validator is first checked against the contract's own examples: the valid ones pass, the
  ones in `invalid/` fail.
  """
  use ExUnit.Case, async: false
  use ExUnitProperties

  import Orchestrator.Test.Model
  alias Orchestrator.Domain.{Ledger, Totals}
  alias Orchestrator.{Payments, Provider, Store}
  alias Orchestrator.Provider.Mock

  @notes Path.expand("../../../../notes", __DIR__)
  @schema_path Path.join(@notes, "adapter-contract.schema.json")
  @examples Path.join(@notes, "adapter-contract-examples")

  setup_all do
    root = @schema_path |> File.read!() |> Jason.decode!() |> JSV.build!(formats: true)
    %{root: root}
  end

  defp valid?(root, message), do: match?({:ok, _}, JSV.validate(message, root))

  defp assert_valid(root, message) do
    case JSV.validate(message, root) do
      {:ok, _} ->
        :ok

      {:error, e} ->
        flunk("not valid against the schema:\n#{inspect(message)}\n#{Exception.message(e)}")
    end
  end

  test "the validator agrees with the contract's examples", %{root: root} do
    good = Path.wildcard(Path.join(@examples, "*.json"))
    bad = Path.wildcard(Path.join([@examples, "invalid", "*.json"]))
    assert length(good) == 33 and length(bad) == 7

    for f <- good,
        do: assert(valid?(root, f |> File.read!() |> Jason.decode!()), "#{f} should be valid")

    for f <- bad,
        do: refute(valid?(root, f |> File.read!() |> Jason.decode!()), "#{f} should be invalid")
  end

  test "a worked scenario through the mock: every message validates and every transition happens",
       %{root: root} do
    w = world(list: "all")
    s = w.store
    at = t0()
    later = DateTime.add(at, 86_400)

    :ok = Store.transact(s, &Ledger.put_collection(&1, collection("c1")))
    assert {:error, {:capabilities, _, %{"code" => "wallet_address_unknown"}}} = open_unknown(s)
    :ok = Payments.open_collection(s, "c1", at)

    for i <- 1..7 do
      :ok = Store.transact(s, &Ledger.put_obligation(&1, obligation("o#{i}", "c1", [25])))
      :ok = Store.transact(s, &Ledger.issue(&1, "o#{i}", d0()))
    end

    # o1 — F3: a partial payment, its request expires, a replacement for the remainder completes.
    {:ok, a1} = Payments.start_attempt(s, "o1", attempt_id: "a1", at: at, expires_at: later)
    :ok = Mock.script_payment(w.mock, {:partial, 10})
    {:ok, %{"state" => "failed"}} = Payments.pay_as(s, "a1", payer())
    Payments.apply_events(s)
    # Payer-side events credit nothing: the attempt moves only when the receiving side is read.
    assert state(s, "a1") == :open
    {:ok, _} = Payments.reconcile_attempt(s, "a1")
    assert state(s, "a1") == :receiving
    :ok = Mock.force_expire(w.mock, a1.url)
    {:ok, _} = Payments.reconcile_attempt(s, "a1")
    assert state(s, "a1") == :expired
    {:ok, a2} = Payments.start_attempt(s, "o1", attempt_id: "a2", at: at, expires_at: later)
    assert a2.requested == 15
    {:ok, op} = Payments.pay_as(s, "a2", payer())

    {:ok, _} =
      Provider.call(Mock.provider(w.mock), :read_payment, %{
        "url" => op["url"],
        "authorisationId" => Store.ledger(s).attempts["a2"].authorisation_id
      })

    Payments.apply_events(s)
    {:ok, _} = Payments.reconcile_attempt(s, "a2")
    Payments.apply_events(s)
    assert state(s, "a2") == :complete
    assert Totals.state(Store.ledger(s), Store.ledger(s).obligations["o1"]) == :paid

    # o2 — a refused creation; a lost creation found by its identifier (G1); consent lapses
    # (F1); the attempt is given up after a confirming read, closed and its authorisation cancelled.
    :ok = Mock.script_create(w.mock, {:refuse, "rate_limited"})

    {:ok, %{state: :failed}} =
      Payments.start_attempt(s, "o2", attempt_id: "b1", at: at, expires_at: later)

    :ok = Mock.script_create(w.mock, {:lost, "transport"})

    {:ok, %{state: :created}} =
      Payments.start_attempt(s, "o2", attempt_id: "b2", at: at, expires_at: later)

    :ok = Payments.resolve_lost_creation(s, "b2")
    assert state(s, "b2") == :open
    :ok = Mock.script_consent(w.mock, :lapse)
    {:error, %{"code" => "consent_lapsed"}} = Payments.pay_as(s, "b2", payer())
    Payments.apply_events(s)
    :ok = Mock.advance(w.mock, 60)
    {:ok, :failed} = Payments.give_up_attempt(s, "b2")
    Payments.apply_events(s)
    assert state(s, "b2") == :failed

    # o3 — closed early by the wallet's owner: complete, with nothing received (G2).
    {:ok, c1} = Payments.start_attempt(s, "o3", attempt_id: "c1", at: at, expires_at: later)
    :ok = Mock.close_by_owner(w.mock, c1.url)
    {:ok, %{"completion" => "closed_early"}} = Payments.reconcile_attempt(s, "c1")
    assert state(s, "c1") == :complete
    assert Totals.outstanding(Store.ledger(s), Store.ledger(s).obligations["o3"]) == 25

    # o4 — the payer denies consent; a definite failure after the request expired.
    {:ok, d1} = Payments.start_attempt(s, "o4", attempt_id: "d1", at: at, expires_at: later)
    :ok = Mock.script_consent(w.mock, :deny)
    {:error, %{"code" => "consent_denied"}} = Payments.pay_as(s, "d1", payer())
    Payments.apply_events(s)
    :ok = Mock.force_expire(w.mock, d1.url)

    {:ok, %{"state" => "failed", "sentAmount" => %{"value" => "0"}}} =
      submit_after_expiry(s, w, "d1")

    Payments.apply_events(s)
    {:ok, _} = Payments.reconcile_attempt(s, "d1")
    assert state(s, "d1") == :expired

    {:ok, %{"observation" => %{"status" => "expired"}}} =
      Provider.call(Mock.provider(w.mock), :close_receiving_request, %{"url" => d1.url})

    # o5 — an expiry out of range is refused; an expired unpaid request is gone a week later.
    {:ok, %{state: :failed}} =
      Payments.start_attempt(s, "o5", attempt_id: "e1", at: at, expires_at: DateTime.add(at, -60))

    {:ok, e2} =
      Payments.start_attempt(s, "o5",
        attempt_id: "e2",
        at: at,
        expires_at: DateTime.add(at, 3600)
      )

    :ok = Mock.advance(w.mock, 9 * 86_400)
    {:ok, %{"status" => "not_found"}} = Payments.reconcile_attempt(s, "e2")
    assert state(s, "e2") == :expired

    {:error, %{"code" => "not_found"}} =
      Provider.call(Mock.provider(w.mock), :close_receiving_request, %{"url" => e2.url})

    # o6 — a payment nobody asked for is found by listing the wallet: unmatched.
    :ok =
      Mock.foreign_payment(
        w.mock,
        w_school(),
        "https://d6.localhost:26006/incoming-payments/gift-1",
        5
      )

    :ok = Payments.reconcile_collection(s, "c1")
    assert Totals.unmatched_total(Store.ledger(s), "c1") == 5

    # o7 — an approved authorisation cancelled by the orchestrator itself.
    {:ok, _} =
      Payments.start_attempt(s, "o7",
        attempt_id: "g1",
        at: Mock.now(w.mock),
        expires_at: DateTime.add(Mock.now(w.mock), 3600)
      )

    {:ok, %{"authorisationId" => auth}} = authorise(s, w, "g1")

    {:ok, %{"status" => "approved"}} =
      Provider.call(Mock.provider(w.mock), :continue_authorisation, %{"authorisationId" => auth})

    {:ok, %{"cancelled" => true}} =
      Provider.call(Mock.provider(w.mock), :cancel_authorisation, %{"authorisationId" => auth})

    {:error, %{"code" => "quote_exceeds_limit"}} = submit_with_limit(w, "g1")
    {{:error, %{"code" => "unsupported"}}, extra} = unsupported_list()

    messages = Mock.messages(w.mock) ++ extra
    stop(w)

    for m <- messages, do: assert_valid(root, m)

    # The scenario covers every operation, every observation status and every event type.
    ops =
      messages
      |> Enum.filter(&(&1["kind"] == "result"))
      |> Enum.map(& &1["operation"])
      |> MapSet.new()

    assert MapSet.size(ops) == 10

    statuses =
      for m <- messages, obs = observation(m), obs != nil, into: MapSet.new(), do: obs["status"]

    assert statuses == MapSet.new(~w(open receiving completed expired not_found))
    events = for m <- messages, m["kind"] == "event", into: MapSet.new(), do: m["event"]
    assert MapSet.size(events) == 4
  end

  defp observation(%{"output" => %{"observation" => o}}), do: o
  defp observation(%{"data" => %{"observation" => o}}), do: o
  defp observation(_), do: nil

  defp state(s, aid), do: Store.ledger(s).attempts[aid].state

  defp open_unknown(s) do
    :ok =
      Store.transact(
        s,
        &Ledger.put_collection(
          &1,
          collection("cx", collector: collector(:school, "https://nowhere.localhost/pay/xrp"))
        )
      )

    Payments.open_collection(s, "cx", t0())
  end

  defp authorise(s, w, aid) do
    a = Store.ledger(s).attempts[aid]

    Provider.call(Mock.provider(w.mock), :authorise_payment, %{
      "attemptId" => aid,
      "payerWalletAddress" => payer(),
      "receivingRequestUrl" => a.url,
      "receiveAmount" => amount(a.requested),
      "finishUri" => "https://harness.localhost/return"
    })
  end

  defp submit_after_expiry(s, w, aid) do
    {:ok, %{"authorisationId" => auth}} = authorise(s, w, aid)

    {:ok, _} =
      Provider.call(Mock.provider(w.mock), :continue_authorisation, %{"authorisationId" => auth})

    with {:ok, %{"outgoingPayment" => op}} <-
           Provider.call(Mock.provider(w.mock), :submit_payment, %{"authorisationId" => auth}),
         do: {:ok, op}
  end

  defp submit_with_limit(w, _aid) do
    # A fresh approved authorisation on a new request, then a quote over the limit.
    Provider.call(Mock.provider(w.mock), :submit_payment, %{
      "authorisationId" => last_auth(w),
      "maxDebitAmount" => amount(1)
    })
    |> case do
      {:error, %{"code" => "consent_lapsed"}} ->
        {:ok, %{"authorisationId" => auth}} =
          Provider.call(Mock.provider(w.mock), :authorise_payment, %{
            "attemptId" => "g1",
            "payerWalletAddress" => payer(),
            "receivingRequestUrl" => "https://d6.localhost:26006/incoming-payments/g1",
            "receiveAmount" => amount(25)
          })

        {:ok, _} =
          Provider.call(Mock.provider(w.mock), :continue_authorisation, %{
            "authorisationId" => auth
          })

        Provider.call(Mock.provider(w.mock), :submit_payment, %{
          "authorisationId" => auth,
          "maxDebitAmount" => amount(1)
        })

      other ->
        other
    end
  end

  defp last_auth(w) do
    w.mock
    |> Mock.messages()
    |> Enum.filter(&(&1["operation"] == "authorisePayment" and &1["kind"] == "result"))
    |> List.last()
    |> get_in(["output", "authorisationId"])
  end

  defp unsupported_list do
    {:ok, m} = Mock.start_link(clock: t0(), wallets: [{w_school(), "USD", 9}], list: "none")
    answer = Mock.list_receiving_requests(m, %{"walletAddress" => w_school()})
    messages = Mock.messages(m)
    GenServer.stop(m)
    {answer, messages}
  end

  property "random sequences of operations on the mock produce only schema-valid messages", %{
    root: root
  } do
    check all(
            steps <-
              list_of(
                one_of([
                  tuple({constant(:create), integer(1..50), integer(-100..800_000)}),
                  tuple({constant(:pay), integer(0..5), integer(1..30)}),
                  tuple({constant(:read), integer(0..5)}),
                  tuple({constant(:list), integer(1..5)}),
                  tuple({constant(:close), integer(0..5)}),
                  tuple({constant(:advance), integer(1..900_000)}),
                  tuple(
                    {constant(:payer), integer(0..5), member_of([:approve, :deny, :lapse]),
                     member_of([:full, :fail, {:partial, 3}])}
                  )
                ]),
                max_length: 25
              ),
            max_runs: 60
          ) do
      {:ok, m} =
        Mock.start_link(clock: t0(), wallets: [{w_school(), "USD", 9}], payer_wallets: [payer()])

      Enum.reduce(steps, 0, fn step, n ->
        urls = Mock.created_urls(m)

        pick = fn i ->
          if urls == [],
            do: "https://d6.localhost:26006/incoming-payments/none",
            else: Enum.at(urls, rem(i, length(urls)))
        end

        now = Mock.now(m)

        case step do
          {:create, v, secs} ->
            Mock.create_receiving_request(m, %{
              "attemptId" => "att-#{n}",
              "walletAddress" => w_school(),
              "incomingAmount" => amount(v),
              "expiresAt" => time(DateTime.add(now, secs))
            })

          {:pay, i, v} ->
            Mock.pay(m, pick.(i), v)

          {:read, i} ->
            Mock.read_receiving_request(m, %{"url" => pick.(i)})

          {:list, lim} ->
            Mock.list_receiving_requests(m, %{"walletAddress" => w_school(), "limit" => lim})

          {:close, i} ->
            Mock.close_receiving_request(m, %{"url" => pick.(i)})

          {:advance, secs} ->
            Mock.advance(m, secs)

          {:payer, i, consent, payment} ->
            :ok = Mock.script_consent(m, consent)
            :ok = Mock.script_payment(m, payment)

            with {:ok, %{"authorisationId" => auth}} <-
                   Mock.authorise_payment(m, %{
                     "attemptId" => "att-#{n}",
                     "payerWalletAddress" => payer(),
                     "receivingRequestUrl" => pick.(i),
                     "receiveAmount" => amount(5)
                   }),
                 {:ok, _} <- Mock.continue_authorisation(m, %{"authorisationId" => auth}),
                 do: Mock.submit_payment(m, %{"authorisationId" => auth})
        end

        n + 1
      end)

      messages = Mock.messages(m)
      _ = Mock.drain_events(m)
      GenServer.stop(m)
      for msg <- messages, do: assert_valid(root, msg)
    end
  end
end
