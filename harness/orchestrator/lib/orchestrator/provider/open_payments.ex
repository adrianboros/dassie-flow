defmodule Orchestrator.Provider.OpenPayments do
  @moduledoc """
  The Open Payments adapter: `Orchestrator.Provider` (adapter contract `adapter/1`,
  `notes/adapter-contract.md`) on `open_payments_elixir` 1.0.1 (Hex). Every operation takes the
  contract's input and answers `{:ok, output}` or `{:error, error}` in the contract's JSON shape;
  events are queued and taken with `drain_events/1`.

  Labels: *source* (the SDK's README and changelog, the adapter contract, Dassie at the pin),
  *design choice* (made here, open to challenge).

  ## What is decided here

  - **Wallet addresses with a port.** The clients are built with `allow_wallet_address_port: true`
    (SDK 1.0.1). Dassie's dev nodes run off port 443 when the dev proxy is not used, and name
    themselves with their port (`https://d6.localhost:29006/pay/dsusd`); the SDK refuses a port in
    a wallet address by default because the Open Payments rules forbid one (SDK CHANGELOG 1.0.1).
    The option is non-conforming and is for development networks only (*design choice*; a
    production adapter leaves it off).
  - **The client's identity** is the harness's own wallet address, served by the web endpoint at
    `/client` with its key set at `/client/jwks.json`; `Grant.request/3` fills a map payload's
    missing `client` with it (SDK README, "Authenticated client configuration").
  - **A debit limit for outgoing grants.** Dassie refuses an outgoing grant limited by a receive
    amount alone (*source:* `crates/dassie-payments/src/gnap.rs`, `spec/decisions/receive-limit-alone.md`).
    The adapter therefore takes a quote first, under a quote-only grant that needs no owner
    (*source:* `gnap.rs`, `needs_owner`), and asks the owner to approve a debit limit of the
    quote's debit amount plus 10 % headroom (*design choice*; the headroom covers a rate that
    moves between the quote and the payment). The limit's `receiver` is the receiving request.
  - **Callback verification** uses the SDK's `Interaction.verify_hash/2` with its default
    encoding `:auto` (SDK 1.0.1), which accepts the base64url form Dassie writes.
  - **Nothing is replayed.** A mutation that ends without a complete answer reports
    `outcome: "unknown"`; the adapter never repeats it (contract §7).
  - **Expiry** is judged only from the provider: an authorised read of an incoming payment that
    is not completed and carries no payment method is expired (`expiryBasis: "provider_signal"`,
    contract §4); a list, which carries no methods, compares `expiresAt` with the `Date` header
    of the list response (`provider_clock`).

  The adapter's state (the incoming-payment grants it holds, the authorisations it minted, the
  event queue) lives in an `Agent`; the HTTP calls run in the caller.

  Start it with `start_link/1` and pass `{Orchestrator.Provider.OpenPayments, pid}` around.
  Options: `:key` (an `OpenPayments.Key`), `:client_wallet` (the identity URL), `:transport`
  (Req options for the SDK, for example `adapter:` for tests), `:clock` (a function returning a
  DateTime, for tests).
  """

  @behaviour Orchestrator.Provider

  alias OpenPayments.{
    Client,
    Grant,
    IncomingPayment,
    Interaction,
    OutgoingPayment,
    Quote,
    Token,
    WalletAddress
  }

  alias Orchestrator.Provider.OpenPayments.Transport

  @max_expiry_seconds 604_800
  @default_expiry_seconds 86_400
  @headroom_percent 110
  @consent_seconds 600

  # --- start ----------------------------------------------------------------------------------

  def start_link(opts) do
    transport =
      Keyword.merge(
        [
          adapter: Transport,
          receive_timeout: 30_000,
          allow_wallet_address_port: true
        ],
        Keyword.get(opts, :transport, [])
      )

    {:ok, public} = Client.new_public(transport)

    {:ok, client} =
      Client.new_authenticated(
        [key: Keyword.fetch!(opts, :key), wallet_address: Keyword.fetch!(opts, :client_wallet)] ++
          transport
      )

    agent_opts = if name = opts[:name], do: [name: name], else: []

    Agent.start_link(
      fn ->
        %{
          public: public,
          client: client,
          clock: Keyword.get(opts, :clock, &DateTime.utc_now/0),
          wallets: %{},
          incoming_grants: %{},
          url_wallets: %{},
          auths: %{},
          events: [],
          seq: 0
        }
      end,
      agent_opts
    )
  end

  # --- state ----------------------------------------------------------------------------------

  defp st(h), do: Agent.get(h, & &1)
  defp upd(h, f), do: Agent.update(h, f)
  defp now(h), do: Agent.get(h, & &1.clock).()

  defp next_id(h, prefix) do
    n = Agent.get_and_update(h, fn s -> {s.seq + 1, %{s | seq: s.seq + 1}} end)
    "#{prefix}-#{n}-#{:crypto.strong_rand_bytes(3) |> Base.url_encode64(padding: false)}"
  end

  defp emit(h, type, data) do
    ev = Orchestrator.Provider.event(next_id(h, "e"), type, now(h), data)
    upd(h, fn s -> %{s | events: s.events ++ [ev]} end)
  end

  @impl true
  def drain_events(h), do: Agent.get_and_update(h, fn s -> {s.events, %{s | events: []}} end)

  # --- errors ---------------------------------------------------------------------------------

  defp err(code, message, opts \\ []) do
    e = %{
      "code" => code,
      "outcome" => Keyword.get(opts, :outcome, "none"),
      "retriable" => Keyword.get(opts, :retriable, false),
      "message" => String.slice(message, 0, 1000)
    }

    e = if s = opts[:status], do: Map.put(e, "httpStatus", s), else: e
    {:error, if(c = opts[:provider_code], do: Map.put(e, "providerCode", c), else: e)}
  end

  # SDK error kinds to the contract's codes (contract §7). `mutation?` decides the outcome of an
  # incomplete answer; `ctx` says what the failing call was for (`:wallet`, `:consent`, `:other`).
  defp translate(%OpenPayments.Error{} = e, mutation?, ctx \\ :other) do
    msg = OpenPayments.Error.message(e)
    extra = [status: e.status, provider_code: e.code]
    unknown = if mutation?, do: "unknown", else: "none"
    provider_code = e.code

    case {e.kind, e.status} do
      {k, _} when k in [:configuration, :validation] ->
        err("invalid_input", msg, extra)

      {:signing, _} ->
        err("access_denied", msg, extra)

      {:transport, _} ->
        err("transport", msg, outcome: unknown, retriable: not mutation?)

      {:decoding, _} ->
        err("protocol", msg, [outcome: unknown] ++ extra)

      # Dassie answers 401 `invalid_continuation` for a wrong reference or a grant already
      # continued (`open_payments/consent.rs`): not the payer's refusal.
      {:http, 401} when ctx == :consent and provider_code == "invalid_continuation" ->
        err("invalid_input", msg, extra)

      {:http, s} when s in [401] and ctx == :consent ->
        err("consent_denied", msg, extra)

      {:http, s} when s in [403, 404, 410] and ctx == :consent ->
        err("consent_lapsed", msg, extra)

      {:http, s} when s in [404, 421] and ctx == :wallet ->
        err("wallet_address_unknown", msg, extra)

      {:http, 400} when ctx == :wallet ->
        err("wallet_address_unknown", msg, extra)

      {:http, 400} ->
        err("invalid_input", msg, extra)

      {:http, s} when s in [401, 403] ->
        err("access_denied", msg, extra)

      {:http, 404} ->
        err("not_found", msg, extra)

      {:http, 421} ->
        err("wallet_address_unknown", msg, extra)

      {:http, 429} ->
        err("rate_limited", msg, [retriable: true] ++ extra)

      {:http, 503} ->
        err("unavailable", msg, [outcome: unknown, retriable: true] ++ extra)

      {:http, _} ->
        err("provider_internal", msg, [outcome: unknown] ++ extra)

      _ ->
        err("protocol", msg, [outcome: unknown] ++ extra)
    end
  end

  # --- discovery and grants -------------------------------------------------------------------

  defp discover(h, url) do
    case Map.fetch(st(h).wallets, url) do
      {:ok, w} ->
        {:ok, w}

      :error ->
        Process.put(:op_label, "wallet_address.get")

        case WalletAddress.get(st(h).public, url) do
          {:ok, w} ->
            upd(h, fn s -> %{s | wallets: s.wallets |> Map.put(url, w) |> Map.put(w.id, w)} end)
            {:ok, w}

          {:error, e} ->
            {:error, e}
        end
    end
  end

  defp discover_error(h, url, mutation? \\ false) do
    case discover(h, url) do
      {:ok, w} -> {:ok, w}
      {:error, e} -> translate(e, mutation?, :wallet)
    end
  end

  # The wallet's incoming-payment grant, requested the first time and again when the token has
  # nearly run out (SDK README: tokens are per-call data; the application keeps them).
  defp incoming_token(h, wallet_url, wallet) do
    s = st(h)

    case s.incoming_grants[wallet_url] do
      {token, until} ->
        if System.monotonic_time(:second) < until,
          do: {:ok, token},
          else: new_incoming_grant(h, wallet_url, wallet)

      nil ->
        new_incoming_grant(h, wallet_url, wallet)
    end
  end

  defp new_incoming_grant(h, wallet_url, wallet) do
    Process.put(:op_label, "grant.request(incoming)")

    request = %{
      "access_token" => %{
        "access" => [
          %{
            "type" => "incoming-payment",
            "actions" => ["create", "read", "list", "complete"],
            "identifier" => wallet.id
          }
        ]
      }
    }

    case Grant.request(st(h).client, wallet.auth_server, request) do
      {:ok, %{access_token: %{} = token}} ->
        ttl = token.expires_in || 3600
        until = System.monotonic_time(:second) + max(ttl - 60, 1)

        upd(h, fn s ->
          %{s | incoming_grants: Map.put(s.incoming_grants, wallet_url, {token, until})}
        end)

        {:ok, token}

      {:ok, _} ->
        {:error, :no_token}

      {:error, e} ->
        {:error, e}
    end
  end

  defp incoming_access(h, wallet_url) do
    with {:ok, wallet} <- discover(h, wallet_url),
         {:ok, token} <- incoming_token(h, wallet_url, wallet) do
      {:ok, wallet, token}
    end
  end

  defp access_error({:error, :no_token}),
    do: err("access_denied", "the node issued no incoming-payment token")

  defp access_error({:error, %OpenPayments.Error{} = e}), do: translate(e, false, :wallet)

  # The wallet address a receiving-request URL belongs to: remembered at creation or listing,
  # else the one at the same resource server.
  defp wallet_of_url(h, url) do
    s = st(h)

    case s.url_wallets[url] do
      nil ->
        Enum.find_value(s.wallets, fn {k, w} ->
          if String.starts_with?(url, String.trim_trailing(w.resource_server, "/") <> "/"), do: k
        end)

      w ->
        w
    end
  end

  # --- amounts and observations ---------------------------------------------------------------

  defp amount(nil), do: nil

  defp amount(%{value: v, asset_code: c, asset_scale: s}),
    do: %{"value" => v, "assetCode" => c, "assetScale" => s}

  defp int(%{"value" => v}), do: String.to_integer(v)

  # The observation of one incoming payment (contract §4). `methods` is a list for an authorised
  # read or create, nil for a list.
  defp observation(h, ip, wallet_input, source, date) do
    received = amount(ip.received_amount)
    incoming = amount(ip.incoming_amount)
    reached? = incoming != nil and int(received) >= int(incoming)
    methods = Map.get(ip, :methods)

    {status, completion, basis} =
      cond do
        ip.completed or reached? ->
          {"completed", if(reached?, do: "reached_amount", else: "closed_early"), "none"}

        is_list(methods) and methods == [] ->
          {"expired", nil, "provider_signal"}

        is_nil(methods) and expired_by_date?(ip.expires_at, date) ->
          {"expired", nil, "provider_clock"}

        int(received) > 0 ->
          {"receiving", nil, basis_of(methods, date)}

        true ->
          {"open", nil, basis_of(methods, date)}
      end

    %{
      "url" => ip.id,
      "status" => status,
      "observedAt" => Orchestrator.Provider.time(now(h)),
      # The node's own answer first: a guessed wallet (`wallet_of_url/2`) must never decide
      # which collection a receipt counts for (P9).
      "walletAddress" => ip.wallet_address || wallet_input,
      "attemptId" => attempt_id(ip.metadata),
      "incomingAmount" => incoming,
      "receivedAmount" => received,
      "completed" => ip.completed == true,
      "completion" => completion,
      "expiresAt" => ip.expires_at,
      "createdAt" => ip.created_at,
      "expiryBasis" => basis,
      "source" => source
    }
    |> reject_nil_incoming()
  end

  defp reject_nil_incoming(%{"incomingAmount" => nil} = o), do: Map.delete(o, "incomingAmount")
  defp reject_nil_incoming(o), do: o

  defp basis_of(methods, _date) when is_list(methods), do: "provider_signal"
  defp basis_of(nil, nil), do: "none"
  defp basis_of(nil, _), do: "provider_clock"

  defp expired_by_date?(nil, _), do: false
  defp expired_by_date?(_, nil), do: false

  defp expired_by_date?(expires_at, date) do
    with {:ok, e, _} <- DateTime.from_iso8601(expires_at),
         %DateTime{} = d <- Transport.parse_http_date(date) do
      DateTime.compare(d, e) != :lt
    else
      _ -> false
    end
  end

  defp attempt_id(%{"attemptId" => id}) when is_binary(id), do: id
  defp attempt_id(_), do: nil

  # --- getCapabilities ------------------------------------------------------------------------

  @impl true
  def get_capabilities(h, %{"walletAddress" => url}) do
    with {:ok, _} <- discover_error(h, url) do
      {:ok,
       %{
         "capabilities" => %{
           "provider" => "dassie",
           "maxExpirySeconds" => @max_expiry_seconds,
           "defaultExpirySeconds" => @default_expiry_seconds,
           "list" => "own",
           "close" => true,
           "cancelAuthorisation" => true,
           "metadataMaxBytes" => 4096,
           "expirySignal" => "provider_signal",
           "payerApproval" => "redirect"
         }
       }}
    end
  end

  # --- createReceivingRequest -----------------------------------------------------------------

  @impl true
  def create_receiving_request(h, input) do
    url = input["walletAddress"]
    {:ok, expires, _} = DateTime.from_iso8601(input["expiresAt"])
    secs = DateTime.diff(expires, now(h))

    cond do
      secs <= 0 or secs > @max_expiry_seconds ->
        err(
          "expiry_out_of_range",
          "expiresAt must be in the future and within #{@max_expiry_seconds} seconds"
        )

      int(input["incomingAmount"]) <= 0 ->
        err("invalid_input", "the amount must be positive")

      true ->
        with {:ok, wallet} <- discover_error(h, url),
             :ok <- same_asset(wallet, input["incomingAmount"]) do
          create(h, url, wallet, input)
        end
    end
  end

  defp same_asset(wallet, %{"assetCode" => c, "assetScale" => s}) do
    if wallet.asset_code == c and wallet.asset_scale == s,
      do: :ok,
      else: err("invalid_input", "the amount is not in the wallet address's asset")
  end

  defp create(h, url, wallet, input) do
    case incoming_token(h, url, wallet) do
      {:ok, token} ->
        Process.put(:op_label, "incoming_payment.create")

        payload = %{
          "walletAddress" => wallet.id,
          "incomingAmount" => input["incomingAmount"],
          "expiresAt" => input["expiresAt"],
          "metadata" => %{"attemptId" => input["attemptId"]}
        }

        case IncomingPayment.create(st(h).client, wallet.resource_server, payload,
               access_token: token
             ) do
          {:ok, ip} ->
            upd(h, fn s -> %{s | url_wallets: Map.put(s.url_wallets, ip.id, url)} end)
            {:ok, %{"observation" => observation(h, ip, url, "create", nil)}}

          {:error, e} ->
            translate(e, true)
        end

      other ->
        access_error(other)
    end
  end

  # --- readReceivingRequest -------------------------------------------------------------------

  @impl true
  def read_receiving_request(h, %{"url" => url}) do
    case wallet_of_url(h, url) do
      nil ->
        err("access_denied", "no grant is held for this receiving request's wallet address")

      wallet_url ->
        with {:ok, wallet, token} <- wrap_access(incoming_access(h, wallet_url)) do
          Process.put(:op_label, "incoming_payment.get")

          case IncomingPayment.get(st(h).client, url, access_token: token) do
            {:ok, ip} ->
              _ = wallet
              {:ok, %{"observation" => observation(h, ip, wallet_url, "read", nil)}}

            {:error, %OpenPayments.Error{kind: :http, status: 404}} ->
              {:ok,
               %{
                 "observation" => %{
                   "url" => url,
                   "status" => "not_found",
                   "observedAt" => Orchestrator.Provider.time(now(h))
                 }
               }}

            {:error, e} ->
              translate(e, false)
          end
        end
    end
  end

  defp wrap_access({:ok, _, _} = ok), do: ok
  defp wrap_access({:error, _} = e), do: access_error(e)

  # --- listReceivingRequests ------------------------------------------------------------------

  @impl true
  def list_receiving_requests(h, %{"walletAddress" => url} = input) do
    limit = Map.get(input, "limit", 50)

    with {:ok, wallet, token} <- wrap_access(incoming_access(h, url)) do
      case input["attemptId"] do
        nil -> list_page(h, url, wallet, token, limit, input["cursor"], nil)
        aid -> list_all_pages(h, url, wallet, token, limit, input["cursor"], aid, [])
      end
    end
  end

  # With `attemptId`, the adapter pages through the provider's list itself (contract §5.3): a
  # lost creation is judged absent only after the last page, never on the first alone.
  defp list_all_pages(h, url, wallet, token, limit, cursor, aid, acc) do
    case list_page(h, url, wallet, token, limit, cursor, aid) do
      {:ok, %{"items" => items, "nextCursor" => nil} = out} ->
        {:ok, %{out | "items" => acc ++ items}}

      {:ok, %{"items" => items, "nextCursor" => next}} ->
        list_all_pages(h, url, wallet, token, limit, next, aid, acc ++ items)

      {:error, _} = e ->
        e
    end
  end

  defp list_page(h, url, wallet, token, limit, cursor, aid) do
    Process.put(:op_label, "incoming_payment.list")

    pagination =
      %{"first" => limit}
      |> then(&if(cursor, do: Map.put(&1, "cursor", cursor), else: &1))

    case IncomingPayment.list(st(h).client, wallet.resource_server, wallet.id,
           access_token: token,
           pagination: pagination
         ) do
      {:ok, page} ->
        date = Transport.last_date()
        provider_time = Transport.parse_http_date(date)

        items =
          for ip <- page.result, is_nil(aid) or attempt_id(ip.metadata) == aid do
            upd(h, fn s -> %{s | url_wallets: Map.put(s.url_wallets, ip.id, url)} end)
            observation(h, ip, url, "list", date)
          end

        next = if page.pagination.has_next_page, do: page.pagination.end_cursor, else: nil

        out = %{"scope" => "own", "items" => items, "nextCursor" => next}

        out =
          if provider_time,
            do: Map.put(out, "providerTime", Orchestrator.Provider.time(provider_time)),
            else: out

        {:ok, out}

      {:error, e} ->
        translate(e, false)
    end
  end

  # --- closeReceivingRequest ------------------------------------------------------------------

  @impl true
  def close_receiving_request(h, %{"url" => url} = input) do
    case wallet_of_url(h, url) do
      nil ->
        err("not_found", "no wallet address is known for this receiving request")

      wallet_url ->
        with {:ok, _wallet, token} <- wrap_access(incoming_access(h, wallet_url)) do
          Process.put(:op_label, "incoming_payment.complete")

          case IncomingPayment.complete(st(h).client, url, access_token: token) do
            {:ok, ip} ->
              {:ok, %{"observation" => observation(h, ip, wallet_url, "close", nil)}}

            {:error, %OpenPayments.Error{kind: :http, status: 400}} ->
              # an expired payment cannot be completed: answer with what a read shows
              read_receiving_request(h, Map.take(input, ["url"]))
              |> case do
                {:ok, %{"observation" => o}} ->
                  {:ok, %{"observation" => Map.put(o, "source", "close")}}

                other ->
                  other
              end

            {:error, %OpenPayments.Error{kind: :http, status: 404}} ->
              err("not_found", "the receiving request does not exist", status: 404)

            {:error, e} ->
              translate(e, true)
          end
        end
    end
  end

  # --- authorisePayment -----------------------------------------------------------------------

  @impl true
  def authorise_payment(h, input) do
    payer_url = input["payerWalletAddress"]
    receiver = input["receivingRequestUrl"]
    receive_amount = input["receiveAmount"]

    with {:ok, payer} <- discover_error(h, payer_url),
         {:ok, quote_token} <- quote_grant(h, payer),
         {:ok, quote} <- first_quote(h, payer, quote_token, receiver, receive_amount) do
      limit = headroom(quote.debit_amount)

      # What the payer's wallet quoted and the limit asked for, so the payer can see the price
      # and the rate before approving (contract §6.1).
      priced = %{
        "quote" => %{
          "debitAmount" => amount(quote.debit_amount),
          "receiveAmount" => amount(quote.receive_amount)
        },
        "debitLimit" => limit
      }

      with {:ok, out} <- request_interactive(h, input, payer, receiver, limit),
           do: {:ok, Map.merge(out, priced)}
    end
  end

  defp quote_grant(h, payer) do
    Process.put(:op_label, "grant.request(quote)")

    request = %{
      "access_token" => %{"access" => [%{"type" => "quote", "actions" => ["create", "read"]}]}
    }

    case Grant.request(st(h).client, payer.auth_server, request) do
      {:ok, %{access_token: %{} = t}} -> {:ok, t}
      {:ok, _} -> err("access_denied", "the node asked for an owner's approval of a quote grant")
      {:error, e} -> translate(e, false)
    end
  end

  defp first_quote(h, payer, token, receiver, receive_amount) do
    Process.put(:op_label, "quote.create(for the limit)")

    payload = %{
      "walletAddress" => payer.id,
      "receiver" => receiver,
      "method" => "ilp",
      "receiveAmount" => receive_amount
    }

    case Quote.create(st(h).client, payer.resource_server, payload, access_token: token) do
      {:ok, q} -> {:ok, q}
      {:error, e} -> translate(e, false)
    end
  end

  defp headroom(%{value: v} = debit) do
    limit = div(String.to_integer(v) * @headroom_percent + 99, 100)

    %{
      "value" => Integer.to_string(limit),
      "assetCode" => debit.asset_code,
      "assetScale" => debit.asset_scale
    }
  end

  defp request_interactive(h, input, payer, receiver, debit_limit) do
    auth_id = next_id(h, "auth")
    nonce = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)
    finish = input["finishUri"] && finish_uri(input["finishUri"], auth_id)

    interact =
      if finish,
        do: %{
          "start" => ["redirect"],
          "finish" => %{"method" => "redirect", "uri" => finish, "nonce" => nonce}
        },
        else: %{"start" => ["redirect"]}

    request = %{
      "access_token" => %{
        "access" => [
          %{"type" => "quote", "actions" => ["create", "read"]},
          %{
            "type" => "outgoing-payment",
            "actions" => ["create", "read"],
            "identifier" => payer.id,
            "limits" => %{"receiver" => receiver, "debitAmount" => debit_limit}
          }
        ]
      },
      "interact" => interact
    }

    Process.put(:op_label, "grant.request(outgoing)")

    case Grant.request(st(h).client, payer.auth_server, request) do
      {:ok, %{interact: %{redirect: redirect} = i} = grant} ->
        expires = DateTime.add(now(h), @consent_seconds)

        auth = %{
          attempt_id: input["attemptId"],
          payer: payer,
          receiver: receiver,
          receive_amount: input["receiveAmount"],
          nonce: nonce,
          server_nonce: i.finish,
          grant_endpoint: payer.auth_server,
          continue: grant.continue,
          token: nil,
          grant_limit: debit_limit
        }

        upd(h, fn s -> %{s | auths: Map.put(s.auths, auth_id, auth)} end)

        out = %{
          "authorisationId" => auth_id,
          "status" => "consent_required",
          "interactionUrl" => redirect,
          "consentExpiresAt" => Orchestrator.Provider.time(expires)
        }

        emit(h, "payer.consentRequired", %{
          "attemptId" => input["attemptId"],
          "authorisationId" => auth_id,
          "interactionUrl" => redirect,
          "consentExpiresAt" => out["consentExpiresAt"]
        })

        {:ok, out}

      {:ok, %{access_token: %{} = token} = grant} ->
        auth = %{
          attempt_id: input["attemptId"],
          payer: payer,
          receiver: receiver,
          receive_amount: input["receiveAmount"],
          continue: grant.continue,
          token: token,
          grant_limit: debit_limit
        }

        upd(h, fn s -> %{s | auths: Map.put(s.auths, auth_id, auth)} end)
        {:ok, %{"authorisationId" => auth_id, "status" => "approved"}}

      {:ok, _} ->
        err("protocol", "the grant answer carried neither an interaction nor a token",
          outcome: "unknown"
        )

      {:error, e} ->
        translate(e, false)
    end
  end

  # The adapter names the authorisation in the finish URI, so a callback finds its session.
  defp finish_uri(uri, auth_id) do
    sep = if String.contains?(uri, "?"), do: "&", else: "?"
    uri <> sep <> "authorisation=" <> auth_id
  end

  # --- continueAuthorisation ------------------------------------------------------------------

  @impl true
  def continue_authorisation(h, %{"authorisationId" => id} = input) do
    case st(h).auths[id] do
      nil ->
        err("not_found", "no such authorisation")

      %{token: %{}} ->
        {:ok, %{"authorisationId" => id, "status" => "approved"}}

      auth ->
        do_continue(h, id, auth, input)
    end
  end

  defp do_continue(h, id, auth, input) do
    ref = input["interactRef"]
    hash = input["hash"]

    # The contract takes `interactRef` and `hash` together, or neither (a poll). One without the
    # other is refused: a reference with no hash would otherwise continue the grant unverified.
    verified =
      cond do
        ref != nil and hash != nil ->
          Interaction.verify_hash(hash,
            client_nonce: auth.nonce,
            server_nonce: auth.server_nonce,
            interact_ref: ref,
            grant_endpoint: auth.grant_endpoint
          )

        ref == nil and hash == nil ->
          :ok

        true ->
          :unpaired
      end

    case verified do
      :unpaired ->
        err("invalid_input", "the callback carried an interaction reference or a hash alone")

      {:error, e} ->
        err(
          "invalid_input",
          "the callback hash did not verify: " <> OpenPayments.Error.message(e)
        )

      :ok ->
        Process.put(:op_label, "grant.continue")
        payload = if ref, do: %{"interact_ref" => ref}, else: %{}

        case Grant.continue(st(h).client, auth.continue, payload) do
          {:ok, %{access_token: %{} = token} = g} ->
            upd(h, fn s ->
              %{s | auths: Map.put(s.auths, id, %{auth | token: token, continue: g.continue})}
            end)

            emit(h, "payer.authorisationChanged", %{
              "attemptId" => auth.attempt_id,
              "authorisationId" => id,
              "status" => "approved"
            })

            {:ok, %{"authorisationId" => id, "status" => "approved"}}

          {:ok, g} ->
            upd(h, fn s -> %{s | auths: Map.put(s.auths, id, %{auth | continue: g.continue})} end)

            {:ok,
             %{
               "authorisationId" => id,
               "status" => "pending",
               "retryAfterSeconds" => g.continue.wait || 5
             }}

          {:error, %OpenPayments.Error{kind: :http} = e} ->
            result = translate(e, false, :consent)
            {:error, %{"code" => code}} = result

            status =
              case code do
                "consent_denied" -> "denied"
                "consent_lapsed" -> "lapsed"
                _ -> nil
              end

            if status do
              emit(h, "payer.authorisationChanged", %{
                "attemptId" => auth.attempt_id,
                "authorisationId" => id,
                "status" => status
              })
            end

            result

          {:error, e} ->
            translate(e, true)
        end
    end
  end

  # --- submitPayment --------------------------------------------------------------------------

  @impl true
  def submit_payment(h, %{"authorisationId" => id} = input) do
    case st(h).auths[id] do
      nil ->
        err("not_found", "no such authorisation")

      %{token: nil} ->
        err("consent_lapsed", "the authorisation has no token yet")

      _auth ->
        case claim_submit(h, id) do
          {:submitted, out} ->
            # Re-entry (a second callback, a reload): the payment this authorisation already
            # made, never a second one.
            {:ok, %{"outgoingPayment" => out}}

          :busy ->
            err("invalid_input", "a payment for this authorisation is already being submitted")

          {:claimed, auth} ->
            result =
              with {:ok, _} <- fresh_read(h, auth.receiver),
                   {:ok, quote} <- submit_quote(h, auth),
                   :ok <- within(quote, input["maxDebitAmount"]) do
                create_outgoing(h, id, auth, quote)
              end

            settle_submit(h, id, result)
            result
        end
    end
  end

  # One submission per authorisation, claimed atomically in the adapter's state: a second caller
  # gets the payment already made, or is refused while the first is under way.
  defp claim_submit(h, id) do
    Agent.get_and_update(h, fn s ->
      auth = s.auths[id]

      case Map.get(auth, :submit) do
        {:done, out} -> {{:submitted, out}, s}
        :running -> {:busy, s}
        _ -> {{:claimed, auth}, put_in(s.auths[id][:submit], :running)}
      end
    end)
  end

  # Kept after a payment, and after an unknown outcome (contract §6.3: never submit again);
  # released after a refusal that changed nothing, so the payer may try again.
  defp settle_submit(h, id, result) do
    upd(h, fn s ->
      submit =
        case result do
          {:ok, %{"outgoingPayment" => out}} -> {:done, out}
          {:error, %{"outcome" => "unknown"}} -> :running
          {:error, _} -> nil
        end

      put_in(s.auths[id][:submit], submit)
    end)
  end

  # Dassie hands out credentials for one payment only: read the request afresh before quoting.
  defp fresh_read(h, receiver) do
    case read_receiving_request(h, %{"url" => receiver}) do
      {:ok, %{"observation" => %{"status" => s}}} when s in ["open", "receiving"] ->
        {:ok, s}

      {:ok, %{"observation" => %{"status" => s}}} ->
        err("invalid_input", "the receiving request is #{s}")

      {:error, _} = e ->
        e
    end
  end

  defp submit_quote(h, auth) do
    Process.put(:op_label, "quote.create")

    payload = %{
      "walletAddress" => auth.payer.id,
      "receiver" => auth.receiver,
      "method" => "ilp",
      "receiveAmount" => auth.receive_amount
    }

    case Quote.create(st(h).client, auth.payer.resource_server, payload, access_token: auth.token) do
      {:ok, q} ->
        {:ok, q}

      {:error, %OpenPayments.Error{kind: :http, status: s} = e} when s in [401, 403] ->
        _ = e
        err("consent_lapsed", "the token no longer reaches the quote endpoint", status: s)

      {:error, e} ->
        translate(e, false)
    end
  end

  defp within(_quote, nil), do: :ok

  defp within(quote, %{"value" => max}) do
    if String.to_integer(quote.debit_amount.value) <= String.to_integer(max),
      do: :ok,
      else: err("quote_exceeds_limit", "the quote debits more than the limit")
  end

  defp create_outgoing(h, id, auth, quote) do
    Process.put(:op_label, "outgoing_payment.create")

    case OutgoingPayment.create(
           st(h).client,
           auth.payer.resource_server,
           %{"walletAddress" => auth.payer.id, "quoteId" => quote.id},
           access_token: auth.token
         ) do
      {:ok, op} ->
        out = outgoing(h, op)
        emit_payment(h, id, auth, out)
        {:ok, %{"outgoingPayment" => out}}

      {:error, %OpenPayments.Error{kind: :http, status: s} = e} when s in [401, 403] ->
        _ = e
        err("access_denied", "the grant does not allow this payment (limit or token)", status: s)

      {:error, e} ->
        translate(e, true)
    end
  end

  defp outgoing(h, op) do
    sent = amount(op.sent_amount)
    debit = amount(op.debit_amount)

    state =
      cond do
        op.failed == true -> "failed"
        sent && debit && int(sent) >= int(debit) -> "sent"
        true -> "sending"
      end

    %{
      "url" => op.id,
      "receiver" => op.receiver,
      "state" => state,
      "debitAmount" => debit,
      "receiveAmount" => amount(op.receive_amount),
      "sentAmount" => sent,
      "observedAt" => Orchestrator.Provider.time(now(h))
    }
  end

  defp payer_outcome(%{"state" => "sending"}), do: "in_progress"
  defp payer_outcome(%{"state" => "sent"}), do: "sent"

  defp payer_outcome(%{"state" => "failed", "sentAmount" => %{"value" => v}}),
    do: if(String.to_integer(v) == 0, do: "definite_failure", else: "unknown")

  defp emit_payment(h, id, auth, out) do
    emit(h, "payer.paymentChanged", %{
      "attemptId" => auth.attempt_id,
      "authorisationId" => id,
      "payerOutcome" => payer_outcome(out),
      "outgoingPayment" => out
    })
  end

  # --- readPayment ----------------------------------------------------------------------------

  @impl true
  def read_payment(h, %{"url" => url, "authorisationId" => id}) do
    case st(h).auths[id] do
      %{token: %{} = token} = auth ->
        Process.put(:op_label, "outgoing_payment.get")

        case OutgoingPayment.get(st(h).client, url, access_token: token) do
          {:ok, op} ->
            out = h |> outgoing(op) |> settled_by_receiver(h)
            emit_payment(h, id, auth, out)
            {:ok, %{"outgoingPayment" => out}}

          {:error, e} ->
            translate(e, false)
        end

      _ ->
        err("access_denied", "no token for this authorisation")
    end
  end

  # A Dassie outgoing payment shows no completion over Open Payments: one that delivered its
  # receive amount ends with `failed: false` and a `sentAmount` below its `debitAmount`, which is
  # the quote and keeps STREAM's unspent 1 % margin (evidence/s5-1-d4-balanced.md, D4-P: 50.130 of
  # 50.509 XRP). So a payment that is neither failed nor at its debit asks its receiver: an
  # incoming payment that reached its amount means this one finished having sent it (contract
  # §6.4). A receiver this adapter cannot read, or one short of its amount, leaves it `sending`.
  # The receiver does not say which payment filled it: when two payments of one attempt went into
  # the same request, an earlier one still `sending` is read as `sent` too. The payer's state is a
  # diagnostic only; money is learned from the receiver (S5.4 gate, finding 6).
  defp settled_by_receiver(%{"state" => "sending", "sentAmount" => sent} = out, h)
       when is_map(sent) do
    with true <- int(sent) > 0,
         {:ok, %{"observation" => %{"completion" => "reached_amount"}}} <-
           read_receiving_request(h, %{"url" => out["receiver"]}) do
      %{out | "state" => "sent"}
    else
      _ -> out
    end
  end

  defp settled_by_receiver(out, _h), do: out

  # --- cancelAuthorisation --------------------------------------------------------------------

  @impl true
  def cancel_authorisation(h, %{"authorisationId" => id}) do
    case st(h).auths[id] do
      nil ->
        err("not_found", "no such authorisation")

      auth ->
        if auth.token, do: Token.revoke(st(h).client, auth.token)
        Process.put(:op_label, "grant.cancel")

        result =
          case Grant.cancel(st(h).client, auth.continue) do
            :ok -> :ok
            {:error, %OpenPayments.Error{status: s}} when s in [404, 410] -> :ok
            {:error, e} -> {:error, e}
          end

        case result do
          :ok ->
            emit(h, "payer.authorisationChanged", %{
              "attemptId" => auth.attempt_id,
              "authorisationId" => id,
              "status" => "cancelled"
            })

            {:ok, %{"authorisationId" => id, "cancelled" => true}}

          {:error, e} ->
            translate(e, true)
        end
    end
  end
end
