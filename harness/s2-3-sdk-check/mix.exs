defmodule S23.MixProject do
  use Mix.Project

  # A throwaway check of the Open Payments Elixir SDK (Hex 1.0.0) against a node
  # of a local Dassie dev scenario. See README.md.
  def project do
    [
      app: :s23_sdk_check,
      version: "0.0.0",
      elixir: "~> 1.17",
      deps: [
        {:open_payments_elixir, "1.0.0"},
        {:jason, "~> 1.4"},
        {:bandit, "~> 1.5"},
        {:plug, "~> 1.16"}
      ]
    ]
  end

  def application, do: [extra_applications: [:logger, :crypto]]
end
