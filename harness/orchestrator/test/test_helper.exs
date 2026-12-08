# One planted fault for the whole run, when asked: `PLANTED_FAULT=p1_add_instead_of_set mix test`
# shows which tests catch it (lib/orchestrator/planted_fault.ex).
case System.get_env("PLANTED_FAULT") do
  nil -> :ok
  "" -> :ok
  name -> Orchestrator.PlantedFault.plant!(String.to_atom(name))
end

ExUnit.start()
