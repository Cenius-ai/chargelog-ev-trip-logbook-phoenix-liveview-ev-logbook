defmodule Chargelog.Stats do
  @moduledoc """
  Aggregates for the dashboard, the efficiency trend and the battery
  degradation chart.

  Everything is computed from stored rows — no invented numbers, no randomness
  at render time — and every query is scoped to the caller.
  """

  import Ecto.Query, warn: false

  alias Chargelog.Repo
  alias Chargelog.Scope
  alias Chargelog.Logbook.{BatteryReading, ChargingSession, Drive, Vehicle}

  @month_names ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)

  @doc """
  Headline numbers for the dashboard.

  Returns drive and charging totals plus the distance of the last 30 days with
  its delta against the 30 days before that.
  """
  def dashboard(%Scope{user: user}) do
    drive_totals =
      Repo.one(
        from d in Drive,
          where: d.user_id == ^user.id,
          select: %{
            count: count(d.id),
            distance_km: coalesce(sum(d.distance_km), 0.0),
            energy_kwh: coalesce(sum(d.energy_kwh), 0.0),
            minutes: coalesce(sum(d.duration_min), 0)
          }
      )

    charge_totals =
      Repo.one(
        from c in ChargingSession,
          where: c.user_id == ^user.id,
          select: %{
            count: count(c.id),
            kwh: coalesce(sum(c.kwh_added), 0.0),
            cost_cents: coalesce(sum(c.cost_cents), 0)
          }
      )

    {recent_start, previous_start} = rolling_bounds()

    recent =
      Repo.one(
        from d in Drive,
          where: d.user_id == ^user.id and d.started_at >= ^recent_start,
          select: coalesce(sum(d.distance_km), 0.0)
      )

    previous =
      Repo.one(
        from d in Drive,
          where:
            d.user_id == ^user.id and d.started_at >= ^previous_start and
              d.started_at < ^recent_start,
          select: coalesce(sum(d.distance_km), 0.0)
      )

    %{
      drives:
        Map.put(
          drive_totals,
          :avg_wh_km,
          ratio(drive_totals.energy_kwh, drive_totals.distance_km)
        ),
      charging:
        Map.merge(charge_totals, %{
          avg_price_per_kwh: price(charge_totals.cost_cents, charge_totals.kwh)
        }),
      # Rolling 30-day window: a month-to-date figure reads as broken in the
      # first days of a month, a trailing window never does.
      recent: %{
        distance_km: round1(recent),
        previous_km: round1(previous),
        delta_percent: delta_percent(recent, previous)
      }
    }
  end

  @doc """
  Monthly average efficiency in Wh/km for the last `months` months, oldest
  first. Months without drives come back with `value: nil` so the chart shows a
  gap instead of a fake zero.
  """
  def monthly_efficiency(%Scope{user: user}, months \\ 8) do
    window = month_window(months)

    rows =
      Repo.all(
        from d in Drive,
          where: d.user_id == ^user.id and d.started_at >= ^window.first,
          select: {d.started_at, d.distance_km, d.energy_kwh}
      )

    grouped = Enum.group_by(rows, fn {at, _km, _kwh} -> {at.year, at.month} end)

    Enum.map(window.months, fn {year, month} ->
      case Map.get(grouped, {year, month}) do
        nil ->
          %{
            key: {year, month},
            label: month_label(year, month),
            value: nil,
            drives: 0,
            distance_km: 0.0
          }

        entries ->
          distance = entries |> Enum.map(&elem(&1, 1)) |> Enum.sum()
          energy = entries |> Enum.map(&elem(&1, 2)) |> Enum.sum()

          %{
            key: {year, month},
            label: month_label(year, month),
            value: ratio(energy, distance),
            drives: length(entries),
            distance_km: round1(distance)
          }
      end
    end)
  end

  @doc "Monthly charging spend in cents for the last `months` months."
  def monthly_spend(%Scope{user: user}, months \\ 8) do
    window = month_window(months)

    rows =
      Repo.all(
        from c in ChargingSession,
          where: c.user_id == ^user.id and c.started_at >= ^window.first,
          select: {c.started_at, c.cost_cents, c.kwh_added}
      )

    grouped = Enum.group_by(rows, fn {at, _cents, _kwh} -> {at.year, at.month} end)

    Enum.map(window.months, fn {year, month} ->
      entries = Map.get(grouped, {year, month}, [])

      %{
        key: {year, month},
        label: month_label(year, month),
        cents: entries |> Enum.map(&elem(&1, 1)) |> Enum.sum(),
        kwh: entries |> Enum.map(&elem(&1, 2)) |> Enum.sum()
      }
    end)
  end

  @doc "Energy and cost split per charger type, largest energy first."
  def charger_breakdown(%Scope{user: user}) do
    from(c in ChargingSession,
      where: c.user_id == ^user.id,
      group_by: c.charger_type,
      order_by: [desc: coalesce(sum(c.kwh_added), 0.0)],
      select:
        {c.charger_type, coalesce(sum(c.kwh_added), 0.0), coalesce(sum(c.cost_cents), 0),
         count(c.id)}
    )
    |> Repo.all()
    |> Enum.map(fn {type, kwh, cents, count} ->
      %{type: type, kwh: round1(kwh), cents: cents, count: count}
    end)
  end

  @doc "Distance and efficiency per vehicle."
  def by_vehicle(%Scope{user: user}) do
    rows =
      from(d in Drive,
        where: d.user_id == ^user.id,
        group_by: d.vehicle_id,
        select:
          {d.vehicle_id, count(d.id), coalesce(sum(d.distance_km), 0.0),
           coalesce(sum(d.energy_kwh), 0.0)}
      )
      |> Repo.all()
      |> Map.new(fn {vehicle_id, count, km, kwh} -> {vehicle_id, {count, km, kwh}} end)

    vehicles =
      Repo.all(from v in Vehicle, where: v.user_id == ^user.id, order_by: [asc: v.name])

    Enum.map(vehicles, fn vehicle ->
      {count, km, kwh} = Map.get(rows, vehicle.id, {0, 0.0, 0.0})

      %{
        vehicle: vehicle,
        drives: count,
        distance_km: round1(km),
        avg_wh_km: ratio(kwh, km)
      }
    end)
  end

  @doc """
  Monthly rated range for one vehicle, oldest first, plus the summary numbers the
  battery page shows above the chart.
  """
  def battery_series(%Vehicle{id: vehicle_id} = vehicle, months \\ 18) do
    window = month_window(months)

    rows =
      Repo.all(
        from r in BatteryReading,
          where: r.vehicle_id == ^vehicle_id and r.recorded_on >= ^window.first,
          order_by: [asc: r.recorded_on],
          select: {r.recorded_on, r.rated_range_km, r.capacity_kwh, r.odometer_km}
      )

    grouped = Enum.group_by(rows, fn {date, _range, _cap, _odo} -> {date.year, date.month} end)

    points =
      window.months
      |> Enum.map(fn {year, month} ->
        case Map.get(grouped, {year, month}) do
          nil ->
            nil

          entries ->
            %{
              key: {year, month},
              label: month_label(year, month),
              range_km: mean(Enum.map(entries, &elem(&1, 1))),
              capacity_kwh: mean(Enum.map(entries, &elem(&1, 2))),
              odometer_km: entries |> Enum.map(&elem(&1, 3)) |> Enum.max(fn -> 0.0 end)
            }
        end
      end)
      |> Enum.reject(&is_nil/1)

    %{
      vehicle: vehicle,
      points: points,
      first: List.first(points),
      latest: List.last(points),
      degradation_percent: degradation(points),
      readings: length(rows)
    }
  end

  defp degradation([]), do: nil
  defp degradation([_single]), do: nil

  defp degradation(points) do
    first = List.first(points).range_km
    last = List.last(points).range_km

    if is_number(first) and first > 0 do
      Float.round((first - last) / first * 100, 1)
    end
  end

  ## Helpers

  defp rolling_bounds do
    now = DateTime.utc_now()
    recent_start = DateTime.add(now, -30 * 24 * 3600, :second)
    previous_start = DateTime.add(now, -60 * 24 * 3600, :second)
    {recent_start, previous_start}
  end

  defp month_window(months) do
    now = DateTime.utc_now()

    month_list =
      for offset <- Range.new(-(months - 1), 0), do: shift_month(now.year, now.month, offset)

    {first_year, first_month} = List.first(month_list)

    first =
      %DateTime{
        DateTime.utc_now()
        | year: first_year,
          month: first_month,
          day: 1,
          hour: 0,
          minute: 0,
          second: 0,
          microsecond: {0, 0}
      }

    %{months: month_list, first: first}
  end

  defp shift_month(year, month, offset) do
    total = year * 12 + (month - 1) + offset
    {div(total, 12), rem(total, 12) + 1}
  end

  @doc "Short month label used by chart axes, e.g. `Mar 25`."
  def month_label(year, month) do
    "#{Enum.at(@month_names, month - 1)} #{year |> rem(100) |> Integer.to_string() |> String.pad_leading(2, "0")}"
  end

  defp ratio(_numerator, denominator) when not is_number(denominator) or denominator <= 0, do: nil

  defp ratio(numerator, denominator) do
    Float.round(numerator * 1000 / denominator, 1)
  end

  defp price(cents, kwh) when is_number(kwh) and kwh > 0 do
    Float.round(cents / 100 / kwh, 2)
  end

  defp price(_cents, _kwh), do: nil

  defp delta_percent(_current, previous) when not is_number(previous) or previous <= 0, do: nil

  defp delta_percent(current, previous) do
    Float.round((current - previous) / previous * 100, 1)
  end

  defp mean(values) when values == [], do: nil
  defp mean(values), do: Float.round(Enum.sum(values) / length(values), 1)

  defp round1(nil), do: 0.0
  defp round1(value) when is_integer(value), do: value / 1
  defp round1(value) when is_float(value), do: Float.round(value, 1)
end
