defmodule Orchestrator.PlantedFault do
  @moduledoc """
  Planted faults for the property tests of `notes/money-rules.md` §6.

  Each property there names a one-line mutation of the implementation that its test must catch.
  The mutation is written next to the correct code with `planted/2`:

      planted :p1_add_instead_of_set do
        old + new
      else
        new
      end

  Outside the test environment (`config :orchestrator, planted_faults: false`, the default) the
  macro expands to the `else` branch alone: the faulty code is not compiled into the application.
  In the test environment it expands to a check of the one active fault, which a test switches on
  with `Orchestrator.PlantedFault.with_fault/2` (design choice: one fault at a time, globally, so
  tests that plant faults run synchronously).
  """

  @enabled Application.compile_env(:orchestrator, :planted_faults, false)

  @doc "Whether planted faults are compiled in (true only in the test environment)."
  def enabled?, do: @enabled

  defmacro planted(name, do: faulty, else: correct) do
    if @enabled do
      quote do
        if Orchestrator.PlantedFault.active?(unquote(name)),
          do: unquote(faulty),
          else: unquote(correct)
      end
    else
      correct
    end
  end

  if @enabled do
    @doc false
    def active?(name), do: :persistent_term.get({__MODULE__, :active}, nil) == name

    @doc """
    Runs `fun` with the planted fault `name` switched on, then restores the fault that was active
    before (if any), so a whole run planted with `PLANTED_FAULT` keeps its fault.
    """
    def with_fault(name, fun) do
      before = :persistent_term.get({__MODULE__, :active}, nil)
      :persistent_term.put({__MODULE__, :active}, name)

      try do
        fun.()
      after
        if before,
          do: :persistent_term.put({__MODULE__, :active}, before),
          else: :persistent_term.erase({__MODULE__, :active})
      end
    end

    @doc """
    Plants `name` for the rest of the run (the gate's procedure: `PLANTED_FAULT=<name> mix test`
    runs the whole suite with one fault, to see which tests catch it).
    """
    def plant!(name), do: :persistent_term.put({__MODULE__, :active}, name)
  end
end
