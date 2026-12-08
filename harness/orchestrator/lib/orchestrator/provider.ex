defmodule Orchestrator.Provider do
  @moduledoc """
  The payment provider adapter contract (`notes/adapter-contract.md`, schema
  `notes/adapter-contract.schema.json`, version `adapter/1`) as an Elixir behaviour.

  Each operation takes the contract's `input` and returns `{:ok, output}` or `{:error, error}`,
  both in the contract's JSON shape (maps with string keys, amounts as decimal strings), so that
  they convert to the schema's messages without loss (contract §2: "an Elixir
  `{:ok, output} | {:error, error}`"). Events reach the orchestrator through a queue, drained with
  `c:drain_events/1`.

  A provider is passed around as `{module, handle}`.
  """

  @type handle :: term()
  @type input :: map()
  @type answer :: {:ok, map()} | {:error, map()}

  @callback get_capabilities(handle, input) :: answer
  @callback create_receiving_request(handle, input) :: answer
  @callback read_receiving_request(handle, input) :: answer
  @callback list_receiving_requests(handle, input) :: answer
  @callback close_receiving_request(handle, input) :: answer
  @callback authorise_payment(handle, input) :: answer
  @callback continue_authorisation(handle, input) :: answer
  @callback submit_payment(handle, input) :: answer
  @callback read_payment(handle, input) :: answer
  @callback cancel_authorisation(handle, input) :: answer
  @doc "Takes the events emitted since the last call, oldest first (contract §8)."
  @callback drain_events(handle) :: [map()]

  @operations %{
    get_capabilities: "getCapabilities",
    create_receiving_request: "createReceivingRequest",
    read_receiving_request: "readReceivingRequest",
    list_receiving_requests: "listReceivingRequests",
    close_receiving_request: "closeReceivingRequest",
    authorise_payment: "authorisePayment",
    continue_authorisation: "continueAuthorisation",
    submit_payment: "submitPayment",
    read_payment: "readPayment",
    cancel_authorisation: "cancelAuthorisation"
  }

  @doc "The contract's operation name for a callback name."
  def operation_name(fun), do: Map.fetch!(@operations, fun)

  def call({mod, handle}, fun, input) when is_map_key(@operations, fun),
    do: apply(mod, fun, [handle, input])

  def drain_events({mod, handle}), do: mod.drain_events(handle)

  # --- the contract's JSON pieces -------------------------------------------------------------

  def amount(value, %{code: code, scale: scale}) when is_integer(value),
    do: %{"value" => Integer.to_string(value), "assetCode" => code, "assetScale" => scale}

  def time(%DateTime{} = t), do: t |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  def request(request_id, fun, input),
    do: %{
      "contract" => "adapter/1",
      "kind" => "request",
      "requestId" => request_id,
      "operation" => operation_name(fun),
      "input" => input
    }

  def result(request_id, fun, output),
    do: %{
      "contract" => "adapter/1",
      "kind" => "result",
      "requestId" => request_id,
      "operation" => operation_name(fun),
      "output" => output
    }

  def error(request_id, fun, error),
    do: %{
      "contract" => "adapter/1",
      "kind" => "error",
      "requestId" => request_id,
      "operation" => operation_name(fun),
      "error" => error
    }

  def event(event_id, type, %DateTime{} = at, data),
    do: %{
      "contract" => "adapter/1",
      "kind" => "event",
      "eventId" => event_id,
      "event" => type,
      "occurredAt" => time(at),
      "data" => data
    }
end
