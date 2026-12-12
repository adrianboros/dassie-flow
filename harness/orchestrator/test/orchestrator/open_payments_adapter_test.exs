defmodule Orchestrator.OpenPaymentsAdapterTest do
  @moduledoc """
  The Open Payments adapter, run through the real SDK (`open_payments_elixir`) against a fake
  server (`Orchestrator.Test.FakeOpenPayments`) whose answers have the shapes the dev network's
  nodes gave in the S4.2 run. Every request, result, error and event the adapter produces is
  validated against `notes/adapter-contract.schema.json` with JSV, as the mock's are.

  This tests the adapter's own logic: translation, the debit limit, the callback hash, never
  replaying a mutation. It does not show Dassie behaves like the fake; the run against the
  network does that (`evidence/s4-2-runs.md`).
  """
  use ExUnit.Case, async: false

  alias Orchestrator.Provider
  alias Orchestrator.Provider.OpenPayments, as: Adapter
  alias Orchestrator.Test.FakeOpenPayments, as: Fake

  @schema Path.expand("../../../../notes/adapter-contract.schema.json", __DIR__)
  @t0 ~U[2026-12-17 10:00:00Z]

  setup_all do
    root = @schema |> File.read!() |> Jason.decode!() |> JSV.build!(formats: true)
    %{root: root}
  end

  setup %{root: root} do
    start_supervised!(Fake)
    {:ok, key} = Elixir.OpenPayments.Key.generate("test-key")

    {:ok, h} =
      Adapter.start_link(
        key: key,
        client_wallet: "https://harness.example/client",
        transport: [adapter: Fake],
        clock: fn -> Fake.state().now end
      )

    {:ok, root: root, h: h, seen: start_supervised!({Agent, fn -> [] end})}
  end

  # One call, with the contract's envelopes around it, each validated.
  defp call(ctx, fun, input) do
    id = "r-#{System.unique_integer([:positive])}"
    request = Provider.request(id, fun, input)
    assert_valid(ctx.root, request)
    answer = Provider.call({Adapter, ctx.h}, fun, input)

    envelope =
      case answer do
        {:ok, out} -> Provider.result(id, fun, out)
        {:error, e} -> Provider.error(id, fun, e)
      end

    assert_valid(ctx.root, envelope)
    Enum.each(Provider.drain_events({Adapter, ctx.h}), &assert_valid(ctx.root, &1))
    answer
  end

  defp assert_valid(root, message) do
    case JSV.validate(message, root) do
      {:ok, _} -> :ok
      {:error, e} -> flunk("not valid:\n#{inspect(message)}\n#{Exception.message(e)}")
    end
  end

  defp submitted(ctx) do
    {:ok, %{"authorisationId" => id} = a} = authorise(ctx, ctx.url)

    {:ok, %{"status" => "approved"}} =
      call(
        ctx,
        :continue_authorisation,
        Map.put(callback(a["interactionUrl"]), "authorisationId", id)
      )

    {:ok, %{"outgoingPayment" => op}} =
      call(ctx, :submit_payment, %{
        "authorisationId" => id,
        "maxDebitAmount" => usd(49_995_000_000)
      })

    {id, op}
  end

  defp usd(n), do: %{"value" => to_string(n), "assetCode" => "USD", "assetScale" => 9}

  defp create(ctx, value \\ 45_000_000_000) do
    call(ctx, :create_receiving_request, %{
      "walletAddress" => Fake.receiver(),
      "incomingAmount" => usd(value),
      "expiresAt" => DateTime.to_iso8601(DateTime.add(@t0, 3600)),
      "attemptId" => "att-1"
    })
  end

  defp authorise(ctx, url, value \\ 45_000_000_000) do
    call(ctx, :authorise_payment, %{
      "payerWalletAddress" => Fake.payer(),
      "receivingRequestUrl" => url,
      "receiveAmount" => usd(value),
      "finishUri" => "https://harness.example/finish",
      "attemptId" => "att-1"
    })
  end

  defp callback(auth_url) do
    g = Fake.interaction(auth_url)
    ref = "ref-#{g.n}"

    {:ok, hash} =
      Elixir.OpenPayments.Interaction.hash(
        client_nonce: g.client_nonce,
        server_nonce: g.server_nonce,
        interact_ref: ref,
        grant_endpoint: g.grant_endpoint,
        encoding: :base64url
      )

    %{"interactRef" => ref, "hash" => hash}
  end

  describe "the receiving side" do
    test "capabilities, creation, read, list and close validate and observe correctly", ctx do
      assert {:ok, %{"capabilities" => caps}} =
               call(ctx, :get_capabilities, %{"walletAddress" => Fake.receiver()})

      assert caps["expirySignal"] == "provider_signal" and caps["payerApproval"] == "redirect"

      {:ok, %{"observation" => o}} = create(ctx)
      assert o["status"] == "open" and o["attemptId"] == "att-1" and o["source"] == "create"
      assert o["receivedAmount"]["value"] == "0"
      url = o["url"]

      Fake.receive_money(url, 10_000_000_000)
      {:ok, %{"observation" => r}} = call(ctx, :read_receiving_request, %{"url" => url})
      assert r["status"] == "receiving" and r["receivedAmount"]["value"] == "10000000000"

      Fake.receive_money(url, 35_000_000_000)
      {:ok, %{"observation" => r}} = call(ctx, :read_receiving_request, %{"url" => url})
      assert r["status"] == "completed" and r["completion"] == "reached_amount"

      {:ok, list} = call(ctx, :list_receiving_requests, %{"walletAddress" => Fake.receiver()})
      assert [%{"url" => ^url, "status" => "completed"}] = list["items"]
      assert list["providerTime"] == "2026-12-17T10:00:00Z"
    end

    test "an expired request: no methods on a read is the provider's signal", ctx do
      {:ok, %{"observation" => %{"url" => url}}} = create(ctx)
      Fake.expire(url)

      {:ok, %{"observation" => r}} = call(ctx, :read_receiving_request, %{"url" => url})
      assert r["status"] == "expired" and r["expiryBasis"] == "provider_signal"
    end

    test "a request closed early is complete with completion closed_early", ctx do
      {:ok, %{"observation" => %{"url" => url}}} = create(ctx)

      {:ok, %{"observation" => c}} = call(ctx, :close_receiving_request, %{"url" => url})
      assert c["status"] == "completed" and c["completion"] == "closed_early"
      assert c["source"] == "close"
    end

    test "a listing past the provider's clock shows an unpaid request as expired", ctx do
      {:ok, %{"observation" => %{"url" => url}}} = create(ctx)
      Fake.set_now(DateTime.add(@t0, 7200))

      {:ok, list} = call(ctx, :list_receiving_requests, %{"walletAddress" => Fake.receiver()})

      assert [%{"url" => ^url, "status" => "expired", "expiryBasis" => "provider_clock"}] =
               list["items"]

      assert list["providerTime"] == "2026-12-17T12:00:00Z"
    end

    test "listing by attemptId pages through the whole list, not the first page alone", ctx do
      call(ctx, :get_capabilities, %{"walletAddress" => Fake.receiver()})
      {:ok, %{"observation" => %{"url" => oldest}}} = create(ctx)

      # 4 newer requests: with a page of 2, the first one is on the third page
      for n <- 1..4 do
        Fake.set_now(DateTime.add(@t0, n))

        {:ok, _} =
          call(ctx, :create_receiving_request, %{
            "walletAddress" => Fake.receiver(),
            "incomingAmount" => usd(1),
            "expiresAt" => DateTime.to_iso8601(DateTime.add(@t0, 3600)),
            "attemptId" => "att-n#{n}"
          })
      end

      {:ok, out} =
        call(ctx, :list_receiving_requests, %{
          "walletAddress" => Fake.receiver(),
          "attemptId" => "att-1",
          "limit" => 2
        })

      assert [%{"url" => ^oldest, "attemptId" => "att-1"}] = out["items"]
      assert out["nextCursor"] == nil
      lists = for %{method: :get, path: "/incoming-payments"} = e <- Fake.log(), do: e
      assert length(lists) == 3
    end

    test "an observation carries the wallet address the node gave, not a guess", ctx do
      {:ok, %{"observation" => o}} = create(ctx)

      # A second adapter that never created the request, but has discovered another wallet
      # address of the same node: it may only guess where the URL belongs.
      {:ok, key} = Elixir.OpenPayments.Key.generate("test-key-2")

      {:ok, h2} =
        Adapter.start_link(
          key: key,
          client_wallet: "https://harness.example/client",
          transport: [adapter: Fake],
          clock: fn -> Fake.state().now end
        )

      xrp = "https://receiver.example/pay/xrp"
      {:ok, _} = Provider.call({Adapter, h2}, :get_capabilities, %{"walletAddress" => xrp})

      {:ok, %{"observation" => r}} =
        Provider.call({Adapter, h2}, :read_receiving_request, %{"url" => o["url"]})

      assert r["walletAddress"] == Fake.receiver()
    end

    test "an unknown wallet address and an out-of-range expiry are the contract's errors", ctx do
      Fake.script("wallet", {:fail, 404, "not_found"})

      assert {:error, %{"code" => "wallet_address_unknown"}} =
               call(ctx, :get_capabilities, %{"walletAddress" => Fake.receiver()})

      assert {:error, %{"code" => "expiry_out_of_range"}} =
               call(ctx, :create_receiving_request, %{
                 "walletAddress" => Fake.receiver(),
                 "incomingAmount" => usd(1),
                 "expiresAt" => DateTime.to_iso8601(DateTime.add(@t0, 30 * 86_400)),
                 "attemptId" => "att-x"
               })
    end

    test "a creation that did not get an answer is outcome unknown and is not replayed", ctx do
      call(ctx, :get_capabilities, %{"walletAddress" => Fake.receiver()})
      Fake.script("incoming.create", {:fail, 500, "internal"})

      assert {:error, %{"outcome" => "unknown"}} = create(ctx)
      posts = for %{method: :post, path: "/incoming-payments"} = e <- Fake.log(), do: e
      assert length(posts) == 1
    end
  end

  describe "the paying side" do
    setup ctx do
      {:ok, %{"observation" => %{"url" => url}}} = create(ctx)
      %{url: url}
    end

    test "authorise, callback, submit and read, with a debit limit on the outgoing grant", ctx do
      {:ok, %{"authorisationId" => id, "status" => "consent_required"} = a} =
        authorise(ctx, ctx.url)

      # the quote came first, under a quote-only grant; the interactive grant limits the debit
      g = Fake.last_grant()
      limit = for %{"type" => "outgoing-payment"} = x <- g.access, do: x["limits"]
      assert [%{"debitAmount" => %{"value" => "49995000000"}, "receiver" => url}] = limit
      assert url == ctx.url
      assert String.starts_with?(g.finish_uri, "https://harness.example/finish?authorisation=")

      # The quote and the limit asked for come back with the result (contract §6.1), so the payer
      # can see the price and the rate before approving.
      assert a["quote"]["debitAmount"]["value"] == "45450000000"
      assert a["quote"]["receiveAmount"]["value"] == "45000000000"
      assert a["debitLimit"]["value"] == "49995000000"

      assert {:ok, %{"status" => "approved"}} =
               call(
                 ctx,
                 :continue_authorisation,
                 Map.put(callback(a["interactionUrl"]), "authorisationId", id)
               )

      {:ok, %{"outgoingPayment" => op}} =
        call(ctx, :submit_payment, %{
          "authorisationId" => id,
          "maxDebitAmount" => usd(49_995_000_000)
        })

      assert op["state"] == "sending" and op["debitAmount"]["value"] == "45450000000"

      {:ok, %{"outgoingPayment" => ^op}} =
        call(ctx, :read_payment, %{"url" => op["url"], "authorisationId" => id})
    end

    # Dassie reports a finished payment as not failed, with `sentAmount` below the quoted debit
    # (the unspent STREAM margin), and no completed flag: the receiver's report decides.
    test "a payment short of its debit is sent once its receiver reached its amount", ctx do
      {id, op} = submitted(ctx)
      read = fn -> call(ctx, :read_payment, %{"url" => op["url"], "authorisationId" => id}) end

      Fake.send_money(op["url"], 45_000_000_000)
      Fake.receive_money(ctx.url, 44_000_000_000)
      assert {:ok, %{"outgoingPayment" => %{"state" => "sending"}}} = read.()

      Fake.receive_money(ctx.url, 1_000_000_000)

      assert {:ok, %{"outgoingPayment" => %{"state" => "sent"} = sent}} =
               Provider.call({Adapter, ctx.h}, :read_payment, %{
                 "url" => op["url"],
                 "authorisationId" => id
               })

      assert sent["sentAmount"]["value"] == "45000000000"
      assert sent["debitAmount"]["value"] == "45450000000"

      changed =
        for %{"event" => "payer.paymentChanged", "data" => d} = e <-
              Provider.drain_events({Adapter, ctx.h}) do
          assert_valid(ctx.root, e)
          d
        end

      assert [%{"payerOutcome" => "sent"}] = changed
    end

    test "nothing sent yet stays sending, without asking the receiver", ctx do
      {id, op} = submitted(ctx)
      Fake.receive_money(ctx.url, 45_000_000_000)
      before = length(Fake.log())

      assert {:ok, %{"outgoingPayment" => %{"state" => "sending"}}} =
               call(ctx, :read_payment, %{"url" => op["url"], "authorisationId" => id})

      gets =
        for %{method: :get, path: "/incoming-payments/" <> _} = e <- Enum.drop(Fake.log(), before),
            do: e

      assert gets == []
    end

    test "a callback hash that does not verify is refused, and the grant is not continued", ctx do
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)
      bad = %{callback(iu) | "hash" => String.duplicate("A", 43)}

      assert {:error, %{"code" => "invalid_input"}} =
               call(ctx, :continue_authorisation, Map.put(bad, "authorisationId", id))

      assert Enum.all?(Fake.log(), &(not String.starts_with?(&1.path, "/gnap/continue")))
    end

    test "a callback with a reference and no hash, or a hash and no reference, is refused", ctx do
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)
      cb = callback(iu)

      # The contract's schema refuses such a request (both or neither); a browser's `/finish`
      # query is not checked against it, so the adapter refuses it too.
      for half <- [Map.delete(cb, "hash"), Map.delete(cb, "interactRef")] do
        assert {:error, %{"code" => "invalid_input"} = e} =
                 Provider.call(
                   {Adapter, ctx.h},
                   :continue_authorisation,
                   Map.put(half, "authorisationId", id)
                 )

        assert_valid(ctx.root, Provider.error("r-half", :continue_authorisation, e))
      end

      assert Enum.all?(Fake.log(), &(not String.starts_with?(&1.path, "/gnap/continue")))
    end

    test "re-entry: a second submit of one authorisation makes no second payment", ctx do
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)
      {:ok, _} = call(ctx, :continue_authorisation, Map.put(callback(iu), "authorisationId", id))

      {:ok, %{"outgoingPayment" => op}} = call(ctx, :submit_payment, %{"authorisationId" => id})
      # the browser comes back a second time: the callback again, then submit again
      {:ok, %{"status" => "approved"}} =
        call(ctx, :continue_authorisation, Map.put(callback(iu), "authorisationId", id))

      assert {:ok, %{"outgoingPayment" => ^op}} =
               call(ctx, :submit_payment, %{"authorisationId" => id})

      posts = for %{method: :post, path: "/outgoing-payments"} = e <- Fake.log(), do: e
      assert length(posts) == 1
    end

    test "concurrent submits of one authorisation make one payment", ctx do
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)
      {:ok, _} = call(ctx, :continue_authorisation, Map.put(callback(iu), "authorisationId", id))

      results =
        1..4
        |> Enum.map(fn _ ->
          Task.async(fn ->
            Provider.call({Adapter, ctx.h}, :submit_payment, %{"authorisationId" => id})
          end)
        end)
        |> Enum.map(&Task.await/1)

      assert Enum.count(results, &match?({:ok, _}, &1)) >= 1

      assert Enum.all?(
               results,
               &(match?({:ok, _}, &1) or match?({:error, %{"code" => "invalid_input"}}, &1))
             )

      posts = for %{method: :post, path: "/outgoing-payments"} = e <- Fake.log(), do: e
      assert length(posts) == 1
    end

    test "after a refusal that changed nothing, the payer may submit again", ctx do
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)
      {:ok, _} = call(ctx, :continue_authorisation, Map.put(callback(iu), "authorisationId", id))

      assert {:error, %{"code" => "quote_exceeds_limit"}} =
               call(ctx, :submit_payment, %{"authorisationId" => id, "maxDebitAmount" => usd(1)})

      assert {:ok, %{"outgoingPayment" => _}} =
               call(ctx, :submit_payment, %{"authorisationId" => id})
    end

    test "the payer denies, or the consent lapses", ctx do
      for {mode, code} <- [{:denied, "consent_denied"}, {:lapsed, "consent_lapsed"}] do
        Fake.continue_mode(mode)
        {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)

        assert {:error, %{"code" => ^code}} =
                 call(ctx, :continue_authorisation, Map.put(callback(iu), "authorisationId", id))
      end
    end

    test "an invalid continuation is not reported as the payer's refusal", ctx do
      Fake.continue_mode(:invalid)
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)

      assert {:error, %{"code" => "invalid_input"}} =
               Provider.call(
                 {Adapter, ctx.h},
                 :continue_authorisation,
                 Map.put(callback(iu), "authorisationId", id)
               )

      events = Provider.drain_events({Adapter, ctx.h})
      refute Enum.any?(events, &(&1["event"] == "payer.authorisationChanged"))
    end

    test "a grant the payer has not yet answered is pending with a wait", ctx do
      Fake.continue_mode(:pending)
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)

      assert {:ok, %{"status" => "pending", "retryAfterSeconds" => 7}} =
               call(ctx, :continue_authorisation, Map.put(callback(iu), "authorisationId", id))
    end

    test "a quote above the caller's maximum is refused before any payment is created", ctx do
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)
      {:ok, _} = call(ctx, :continue_authorisation, Map.put(callback(iu), "authorisationId", id))

      assert {:error, %{"code" => "quote_exceeds_limit"}} =
               call(ctx, :submit_payment, %{
                 "authorisationId" => id,
                 "maxDebitAmount" => usd(45_000_000_000)
               })

      assert Enum.all?(Fake.log(), &(&1.path != "/outgoing-payments"))
    end

    test "submitting against an expired request is refused after a fresh read", ctx do
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)
      {:ok, _} = call(ctx, :continue_authorisation, Map.put(callback(iu), "authorisationId", id))
      Fake.expire(ctx.url)

      assert {:error, %{"code" => "invalid_input"}} =
               call(ctx, :submit_payment, %{"authorisationId" => id})

      assert Enum.all?(Fake.log(), &(&1.path != "/outgoing-payments"))
    end

    test "an outgoing payment whose creation got no answer is unknown and is not replayed", ctx do
      {:ok, %{"authorisationId" => id, "interactionUrl" => iu}} = authorise(ctx, ctx.url)
      {:ok, _} = call(ctx, :continue_authorisation, Map.put(callback(iu), "authorisationId", id))
      Fake.script("outgoing.create", {:fail, 502, "bad_gateway"})

      assert {:error, %{"outcome" => "unknown"}} =
               call(ctx, :submit_payment, %{"authorisationId" => id})

      posts = for %{method: :post, path: "/outgoing-payments"} = e <- Fake.log(), do: e
      assert length(posts) == 1
    end

    test "unknown authorisations are not_found", ctx do
      assert {:error, %{"code" => "not_found"}} =
               call(ctx, :continue_authorisation, %{"authorisationId" => "nope"})

      assert {:error, %{"code" => "not_found"}} =
               call(ctx, :submit_payment, %{"authorisationId" => "nope"})
    end
  end

  test "no secret reaches a message: tokens and shared secrets never appear", ctx do
    {:ok, %{"observation" => %{"url" => url}} = out} = create(ctx)
    {:ok, a} = authorise(ctx, url)

    blob = inspect([out, a, Provider.drain_events({Adapter, ctx.h})])
    refute blob =~ "token-secret"
    refute blob =~ "fake-secret"
    refute blob =~ "continue-secret"
  end
end
