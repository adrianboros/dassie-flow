defmodule Orchestrator.Fixtures do
  @moduledoc """
  The fixture set (`fixtures/*.json`, format `fixtures/fixtures.schema.json`, described in
  `notes/fixtures.md`) as the harness's seed data. The JSON files are read as they are and never
  written.

  - `load/1` reads every file and indexes the set by kind and id.
  - `seed/2` puts collections and obligations into a ledger: collectors resolve to their wallet
    addresses through `directory.json`; open and closed collections get their wallets snapshotted
    as if they had been opened; an obligation's lines, schedule and waivers are taken from the file
    unchanged. A stored state of `paid` is seeded as `open`, since `paid` is computed (design
    choice; no fixture obligation is stored as paid).
  """

  alias Orchestrator.Domain.{Collection, ContributionObligation, Ledger}

  @default_dir Path.expand("../../../../fixtures", __DIR__)

  def default_dir, do: Application.get_env(:orchestrator, :fixtures_dir, @default_dir)

  @kinds ~w(wallets organisations members families collectors collections obligations)

  def load(dir \\ default_dir()) do
    files =
      dir
      |> Path.join("*.json")
      |> Path.wildcard()
      |> Enum.reject(&String.ends_with?(&1, "fixtures.schema.json"))
      |> Map.new(&{Path.basename(&1), &1 |> File.read!() |> Jason.decode!()})

    by =
      Map.new(@kinds, fn k ->
        {k,
         files |> Map.values() |> Enum.flat_map(&Map.get(&1, k, [])) |> Map.new(&{&1["id"], &1})}
      end)

    %{files: files, by: by}
  end

  def wallet_address(set, wallet_id), do: set.by["wallets"][wallet_id]["address"]

  def collector(set, collector_id) do
    c = Map.fetch!(set.by["collectors"], collector_id)
    w = set.by["wallets"][c["wallet"]]

    %{
      id: c["id"],
      kind: String.to_atom(c["kind"]),
      wallet_address: w["address"],
      asset: %{code: w["assetCode"], scale: w["assetScale"]}
    }
  end

  @doc "Seeds the ledger with the set's collections (all, or the ids given) and their obligations."
  def seed(%Ledger{} = l, set, collection_ids \\ :all) do
    cols =
      set.by["collections"]
      |> Map.values()
      |> Enum.filter(&(collection_ids == :all or &1["id"] in collection_ids))
      |> Enum.sort_by(& &1["id"])

    l = Enum.reduce(cols, l, fn c, l -> ok!(Ledger.put_collection(l, collection(set, c))) end)
    ids = MapSet.new(cols, & &1["id"])

    set.by["obligations"]
    |> Map.values()
    |> Enum.filter(&MapSet.member?(ids, &1["collection"]))
    |> Enum.sort_by(& &1["id"])
    |> Enum.reduce(l, fn o, l -> ok!(Ledger.put_obligation(l, obligation(o))) end)
  end

  def collection(set, c) do
    legs =
      c["legs"] &&
        Enum.map(c["legs"], fn leg ->
          %{id: leg["id"], collector: collector(set, leg["collector"])}
        end)

    %Collection{
      id: c["id"],
      purpose: c["purpose"],
      kind: String.to_atom(c["kind"]),
      state: String.to_atom(c["state"]),
      organiser: c["organiser"],
      collector: c["collector"] && collector(set, c["collector"]),
      legs: legs,
      asset: %{code: c["asset"]["assetCode"], scale: c["asset"]["assetScale"]},
      starts_with_signup_payment: c["startsWithSignupPayment"],
      schedule_options:
        Enum.map(c["scheduleOptions"], fn opt ->
          %{
            id: opt["id"],
            label: opt["label"],
            parts:
              Enum.map(opt["parts"], &%{weight: &1["weight"], due: Date.from_iso8601!(&1["due"])})
          }
        end),
      due_date: Date.from_iso8601!(c["dueDate"]),
      target: c["target"] && String.to_integer(c["target"])
    }
  end

  def obligation(o) do
    %ContributionObligation{
      id: o["id"],
      collection_id: o["collection"],
      family_id: o["family"],
      state: if(o["state"] == "paid", do: :open, else: String.to_atom(o["state"])),
      schedule_option: o["scheduleOption"],
      issued_on: Date.from_iso8601!(o["issuedOn"]),
      accepted_on: o["acceptedOn"] && Date.from_iso8601!(o["acceptedOn"]),
      lines:
        Enum.map(o["lines"], fn line ->
          %{
            id: line["id"],
            label: line["label"],
            amount: String.to_integer(line["amount"]),
            participant: line["participant"],
            shares:
              line["shares"] &&
                Map.new(line["shares"], &{&1["leg"], String.to_integer(&1["amount"])})
          }
        end),
      schedule:
        Enum.map(
          o["schedule"],
          &%{due: Date.from_iso8601!(&1["due"]), amount: String.to_integer(&1["amount"])}
        ),
      waivers:
        Enum.with_index(o["waivers"] || [], fn w, i ->
          %{
            id: "#{o["id"]}-w#{i + 1}",
            amount: String.to_integer(w["amount"]),
            on: Date.from_iso8601!(w["on"]),
            leg: w["leg"],
            withdrawn_on: nil
          }
        end)
    }
  end

  defp ok!({:ok, l}), do: l
end
