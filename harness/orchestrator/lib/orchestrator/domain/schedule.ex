defmodule Orchestrator.Domain.Schedule do
  @moduledoc """
  Scheduled amounts from a collection's schedule option (`notes/money-rules.md` §2, P10, P18).

  - An option is a list of parts `%{weight, due}`; the parts sum to the whole. A part's amount is
    `floor(total × weight ÷ sum of weights)`, the last part taking the remainder (design choice of
    `notes/fixtures.md`, followed here so that the fixtures' schedules are reproduced exactly).
  - *Starts with a payment at signup*: when the collection's setting is on, the first scheduled
    amount of an instalment schedule (more than one part) falls due on the acceptance date; when
    it is off, on the first scheduled date. Either way there are as many amounts as parts and they
    sum to the whole (P10). A full payment (one part) is not an instalment schedule and is not
    moved (inference from the wording of §2; the fixtures' validator does the same).
  - Applied money fills scheduled amounts oldest due date first (P18).
  """

  import Orchestrator.PlantedFault

  def build(parts, total, signup?, accepted_on) when is_list(parts) do
    weights = Enum.map(parts, & &1.weight)
    sum = Enum.sum(weights)
    amounts = Enum.map(weights, &div(total * &1, sum))
    amounts = List.update_at(amounts, -1, &(&1 + total - Enum.sum(amounts)))

    items =
      parts
      |> Enum.zip(amounts)
      |> Enum.map(fn {p, a} -> %{due: p.due, amount: a} end)

    if signup? and length(parts) > 1 do
      [first | rest] = items

      planted :p10_prepend_signup_instalment do
        [%{first | due: accepted_on}, first | rest]
      else
        [%{first | due: accepted_on} | rest]
      end
    else
      items
    end
  end

  @doc """
  Takes `amount` off the scheduled amounts, latest due date first (owner decision, 8 Dec, Q9):
  a waiver lowers what falls due last, so what is already due stays due. Never below zero.
  """
  def reduce(schedule, amount) when is_integer(amount) and amount <= 0, do: schedule

  def reduce(schedule, amount) when is_integer(amount) do
    order =
      planted :p10_waiver_reduces_earliest do
        schedule
        |> Enum.with_index()
        |> Enum.sort_by(fn {i, n} -> {Date.to_gregorian_days(i.due), n} end, :asc)
      else
        schedule
        |> Enum.with_index()
        |> Enum.sort_by(fn {i, n} -> {Date.to_gregorian_days(i.due), n} end, :desc)
      end

    {cut, _} =
      Enum.map_reduce(order, amount, fn {item, n}, left ->
        take = min(item.amount, left)
        {{n, %{item | amount: item.amount - take}}, left - take}
      end)

    cut |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(&elem(&1, 1))
  end

  @doc """
  Adds `amount` to the latest scheduled amount (owner decision, 8 Dec: an upward adjustment adds to
  the latest scheduled amount, the mirror of a waiver reducing the latest first). Among amounts due
  on the same latest date, the last listed takes it.
  """
  def raise(schedule, amount) when is_integer(amount) and amount <= 0, do: schedule
  def raise([], _amount), do: []

  def raise(schedule, amount) when is_integer(amount) do
    indexed = Enum.with_index(schedule)

    {_, n} =
      planted :p10_raise_earliest do
        Enum.min_by(indexed, fn {i, n} -> {Date.to_gregorian_days(i.due), n} end)
      else
        Enum.max_by(indexed, fn {i, n} -> {Date.to_gregorian_days(i.due), n} end)
      end

    List.update_at(schedule, n, &%{&1 | amount: &1.amount + amount})
  end

  @doc """
  How much of each scheduled amount `applied` fills, oldest due date first. Returns the schedule
  items, each with `:filled`, in due-date order.
  """
  def fill(schedule, applied) do
    ordered = Enum.sort_by(schedule, & &1.due, Date)

    order =
      planted :p18_fill_newest_first do
        Enum.reverse(ordered)
      else
        ordered
      end

    {filled, _} =
      Enum.map_reduce(order, applied, fn item, left ->
        f = min(item.amount, max(left, 0))
        {Map.put(item, :filled, f), left - f}
      end)

    Enum.sort_by(filled, & &1.due, Date)
  end
end
