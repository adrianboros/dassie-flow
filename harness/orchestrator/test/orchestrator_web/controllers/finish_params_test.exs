defmodule OrchestratorWeb.FinishParamsTest do
  @moduledoc """
  The wallet's callback carries the interaction reference and its hash. Phoenix logs request
  parameters; these two must never reach a log (S4.3 found them in a run's log).
  """
  use ExUnit.Case, async: true

  test "the callback's interaction reference and hash are filtered from logs" do
    filtered =
      Phoenix.Logger.filter_values(%{
        "authorisation" => "auth-1",
        "hash" => "secret-hash",
        "interact_ref" => "secret-ref"
      })

    assert filtered["hash"] == "[FILTERED]"
    assert filtered["interact_ref"] == "[FILTERED]"
    assert filtered["authorisation"] == "auth-1"
  end
end
