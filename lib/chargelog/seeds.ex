defmodule Chargelog.Seeds do
  @moduledoc """
  Seeds a believable demo installation: two orgs, six vehicles, ~180 drives,
  ~90 charging sessions, 18 months of battery snapshots per car and a live
  state row per vehicle.

  Idempotent and date-relative: every timestamp is computed from "now", so the
  charts stay populated months after the repo is cloned. Run it with
  `mix ecto.setup` (which calls `priv/repo/seeds.exs`) or
  `mix run priv/repo/seeds.exs`; an empty database is also seeded at boot.

  Demo credentials are documented on the login screen and in the README; this
  module never prints them.
  """

  import Ecto.Query, warn: false

  alias Chargelog.{Accounts, Logbook, Repo, Scope}
  alias Chargelog.Logbook.{BatteryReading, ChargingSession, Drive, Vehicle, Vitals}

  @drives_per_vehicle 30
  @charges_per_vehicle 15
  @battery_months 18

  @orgs [
    %{
      name: "Cenius Demo Garage",
      slug: "cenius-demo",
      members: [
        %{
          email: "cenius@cenius.ai",
          password: "cenius",
          display_name: "Cenius Demo",
          role: :admin
        },
        %{
          email: "sam@chargelog.dev",
          password: "chargelog-sam",
          display_name: "Sam Voss",
          role: :member
        }
      ],
      driver: "cenius@cenius.ai",
      vehicles: [
        %{
          name: "Blue Comet",
          model: "Tesla Model 3 Long Range",
          trim: "Dual Motor · AWD",
          plate: "EL 48213",
          battery_kwh: 75.0,
          rated_range_km: 602.0,
          base_wh_km: 148
        },
        %{
          name: "Grey Fox",
          model: "Tesla Model Y Long Range",
          trim: "Dual Motor · AWD",
          plate: "EK 90117",
          battery_kwh: 75.0,
          rated_range_km: 533.0,
          base_wh_km: 163
        },
        %{
          name: "Midnight",
          model: "Tesla Model S Plaid",
          trim: "Tri Motor · AWD",
          plate: "EL 77120",
          battery_kwh: 95.0,
          rated_range_km: 600.0,
          base_wh_km: 171
        }
      ]
    },
    %{
      name: "Ava Fleet",
      slug: "ava-fleet",
      members: [
        %{
          email: "ava@chargelog.dev",
          password: "chargelog-ava",
          display_name: "Ava Lindqvist",
          role: :admin
        }
      ],
      driver: "ava@chargelog.dev",
      vehicles: [
        %{
          name: "North Star",
          model: "Polestar 2 Long Range",
          trim: "Dual Motor",
          plate: "DH 20418",
          battery_kwh: 78.0,
          rated_range_km: 551.0,
          base_wh_km: 172
        },
        %{
          name: "Sun Runner",
          model: "Kia EV6 GT-Line",
          trim: "AWD",
          plate: "DH 55109",
          battery_kwh: 77.4,
          rated_range_km: 528.0,
          base_wh_km: 168
        },
        %{
          name: "Green Arrow",
          model: "Nissan Leaf e+",
          trim: "Tekna",
          plate: "DH 30633",
          battery_kwh: 59.0,
          rated_range_km: 385.0,
          base_wh_km: 176
        }
      ]
    }
  ]

  @routes [
    {"Home — Sagene", "Work — Skøyen", :commute, 6.4, 34},
    {"Work — Skøyen", "Home — Sagene", :commute, 6.9, 31},
    {"Home — Sagene", "Oslo Airport (OSL)", :business, 48.2, 72},
    {"Skøyen", "Lillehammer", :road_trip, 178.4, 91},
    {"Home — Sagene", "Bislett", :errand, 3.2, 26},
    {"Oslo", "Drøbak", :weekend, 42.6, 63},
    {"Home — Sagene", "Sandvika", :commute, 21.5, 48},
    {"Skøyen", "Hønefoss", :business, 66.3, 78},
    {"Home — Sagene", "Tryvann", :weekend, 12.8, 30},
    {"Oslo", "Gøteborg", :road_trip, 293.0, 96}
  ]

  @notes [
    "Preconditioned for ten minutes before leaving — cabin was warm at departure.",
    "Ferry crossing on the way; the car held its charge on the deck.",
    "Roadworks on the E18, stop-and-go for about twenty minutes.",
    "Outside temperature just below freezing, so efficiency was worse than usual.",
    "Fully loaded with ski gear and four people.",
    nil,
    nil,
    "Charged at the destination while we had lunch."
  ]

  @chargers [
    {:home, "Home — Sagene (11 kW AC)", 19},
    {:supercharger, "Tesla Supercharger — Lier", 43},
    {:destination, "Destination — Thon Hotel OSL", 26},
    {:public, "Public AC — Majorstuen", 34},
    {:home, "Home — Sagene (11 kW AC)", 21},
    {:supercharger, "Tesla Supercharger — Gol", 45}
  ]

  @doc "Seeds everything. Re-running is a no-op for rows that already exist."
  def run do
    # Deterministic randomness: the seed produces the same installation every
    # time, which keeps the chart numbers (and the tests) stable.
    :rand.seed(:exsss, {20_251_101, 4_821, 91})

    for org_spec <- @orgs do
      org = Accounts.ensure_org(org_spec.name, org_spec.slug)

      members = Enum.map(org_spec.members, &Accounts.ensure_member(org, &1))
      driver = Enum.find(members, &(&1.email == org_spec.driver))

      Enum.each(org_spec.vehicles, fn vehicle_spec ->
        vehicle = ensure_vehicle(org, members, vehicle_spec)
        scope = Scope.for_user(driver)

        seed_drives(scope, vehicle, vehicle_spec.base_wh_km)
        seed_charging(scope, vehicle)
        seed_battery_history(vehicle)
        seed_vitals(vehicle)
      end)
    end

    :ok
  end

  ## Vehicles

  defp ensure_vehicle(%Accounts.Org{} = org, members, attrs) do
    case Repo.get_by(Vehicle, org_id: org.id, name: attrs.name) do
      %Vehicle{} = vehicle ->
        vehicle

      nil ->
        owner = List.first(members)

        {:ok, vehicle} =
          %Vehicle{user_id: owner.id, org_id: org.id}
          |> Vehicle.changeset(
            Map.take(attrs, [:name, :model, :trim, :plate, :battery_kwh, :rated_range_km])
          )
          |> Repo.insert()

        vehicle
    end
  end

  ## Drives

  defp seed_drives(%Scope{} = scope, %Vehicle{} = vehicle, base_wh_km) do
    if Repo.exists?(from d in Drive, where: d.vehicle_id == ^vehicle.id) do
      :ok
    else
      now = DateTime.utc_now()

      specs =
        for index <- Range.new(0, @drives_per_vehicle - 1) do
          # Spread the drives over the last ~8 months so the efficiency trend
          # has real month-to-month shape, and pack several per week.
          months_ago = min(7, div(index * 8, @drives_per_vehicle))
          {year, month} = shift_month(now.year, now.month, -months_ago)
          route = Enum.at(@routes, rem(index * 3 + div(index, 4), length(@routes)))
          {start_place, end_place, category, distance, avg_speed} = route

          day = 2 + rem(index * 7, 26)
          date = date_in(year, month, day)
          hour = 6 + rem(index * 5, 13)
          minute = rem(index * 17, 60)

          distance_km = Float.round(distance * (0.85 + :rand.uniform() * 0.35), 1)
          efficiency = base_wh_km * winter_factor(month) * (0.94 + :rand.uniform() * 0.14)
          energy_kwh = Float.round(distance_km * efficiency / 1000, 2)
          speed = avg_speed * (0.85 + :rand.uniform() * 0.3)
          duration = max(round(distance_km / speed * 60), 4)

          soc_start = 15 + rem(index * 11, 80)
          soc_used = round(energy_kwh / vehicle.battery_kwh * 100)
          soc_end = max(soc_start - soc_used, 3)

          %{
            vehicle_id: vehicle.id,
            user_id: scope.user.id,
            started_at: DateTime.new!(date, Time.new!(hour, minute, 0), "Etc/UTC"),
            distance_km: distance_km,
            duration_min: duration,
            energy_kwh: energy_kwh,
            category: category,
            start_place: start_place,
            end_place: end_place,
            soc_start: soc_start,
            soc_end: soc_end,
            outside_temp_c: Float.round(seasonal_temp(month) + (:rand.uniform() - 0.5) * 4, 1),
            notes:
              if(rem(index, 3) == 0, do: Enum.at(@notes, rem(index, length(@notes))), else: nil)
          }
        end
        |> Enum.reject(fn spec -> DateTime.compare(spec.started_at, now) == :gt end)

      Enum.each(specs, fn spec ->
        %Drive{user_id: scope.user.id, org_id: Scope.org_id(scope), vehicle_id: vehicle.id}
        |> Drive.changeset(spec)
        |> Repo.insert!(on_conflict: :nothing)
      end)

      :ok
    end
  end

  ## Charging sessions

  defp seed_charging(%Scope{} = scope, %Vehicle{} = vehicle) do
    if Repo.exists?(from c in ChargingSession, where: c.vehicle_id == ^vehicle.id) do
      :ok
    else
      now = DateTime.utc_now()

      for index <- Range.new(0, @charges_per_vehicle - 1) do
        {type, location, price_cents} = Enum.at(@chargers, rem(index, length(@chargers)))
        # Roughly every 18 days over the last ~8 months.
        started_at =
          now
          |> DateTime.add(-(index * 18 + 3) * 24 * 3600 - index * 137, :second)
          |> DateTime.truncate(:second)

        kwh = Float.round(18.0 + :rand.uniform() * 40.0, 1)
        soc_start = 8 + rem(index * 9, 70)
        soc_end = min(soc_start + round(kwh / vehicle.battery_kwh * 100), 100)

        %ChargingSession{
          user_id: scope.user.id,
          org_id: Scope.org_id(scope),
          vehicle_id: vehicle.id
        }
        |> ChargingSession.changeset(%{
          started_at: started_at,
          ended_at: DateTime.add(started_at, round(kwh / 9.0 * 60) + 12, :minute),
          kwh_added: kwh,
          cost: Float.round(kwh * price_cents / 100, 2),
          charger_type: type,
          location: location,
          soc_start: soc_start,
          soc_end: soc_end
        })
        |> Repo.insert!(on_conflict: :nothing)
      end

      :ok
    end
  end

  ## Battery health

  defp seed_battery_history(%Vehicle{} = vehicle) do
    today = Date.utc_today()

    for offset <- Range.new(-(@battery_months - 1), 0) do
      {year, month} = shift_month(today.year, today.month, offset)
      index = offset + @battery_months - 1
      recorded_on = date_in(year, month, 2)

      case Repo.get_by(BatteryReading, vehicle_id: vehicle.id, recorded_on: recorded_on) do
        %BatteryReading{} ->
          :ok

        nil ->
          decay = 1 - index * 0.0038
          ripple = 1 + :math.sin(index / 1.9) * 0.011
          range = Float.round(vehicle.rated_range_km * decay * ripple, 1)
          capacity = Float.round(vehicle.battery_kwh * (1 - index * 0.0031), 1)
          odometer = Float.round(5_400 + index * 1_180 + :rand.uniform() * 320, 1)

          %BatteryReading{vehicle_id: vehicle.id, org_id: vehicle.org_id}
          |> BatteryReading.changeset(%{
            recorded_on: recorded_on,
            rated_range_km: range,
            capacity_kwh: capacity,
            odometer_km: odometer
          })
          |> Repo.insert(on_conflict: :nothing)
      end
    end
  end

  ## Live state

  defp seed_vitals(%Vehicle{} = vehicle) do
    case Repo.get_by(Vitals, vehicle_id: vehicle.id) do
      %Vitals{} ->
        :ok

      nil ->
        soc = 24.0 + :rand.uniform() * 62.0

        %Vitals{vehicle_id: vehicle.id, org_id: vehicle.org_id}
        |> Vitals.changeset(%{
          soc_percent: Float.round(soc, 1),
          range_km: Float.round(soc / 100 * vehicle.rated_range_km, 1),
          charging_state: if(:rand.uniform() > 0.7, do: :charging, else: :parked),
          charger_power_kw: if(:rand.uniform() > 0.7, do: 11.0, else: 0.0),
          inside_temp_c: Float.round(17.0 + :rand.uniform() * 5, 1),
          outside_temp_c: Float.round(2.0 + :rand.uniform() * 6, 1),
          odometer_km: last_odometer(vehicle),
          speed_kmph: 0.0,
          locked: true
        })
        |> Repo.insert(on_conflict: :nothing)
    end
  end

  defp last_odometer(%Vehicle{} = vehicle) do
    Repo.one(
      from r in BatteryReading,
        where: r.vehicle_id == ^vehicle.id,
        select: max(r.odometer_km)
    ) || 0.0
  end

  @doc "Number of vehicles the seed creates (used by the docs and the tests)."
  def vehicle_count, do: Enum.reduce(@orgs, 0, &(length(&1.vehicles) + &2))

  @doc "Number of orgs the seed creates."
  def org_count, do: length(@orgs)

  ## Date helpers

  defp shift_month(year, month, offset) do
    total = year * 12 + (month - 1) + offset
    {div(total, 12), rem(total, 12) + 1}
  end

  defp date_in(year, month, day) do
    first = Date.new!(year, month, 1)
    Date.new!(year, month, min(day, Date.days_in_month(first)))
  end

  # Cold months cost more energy per kilometre. Keeps the trend chart honest.
  defp winter_factor(month) when month in [12, 1, 2], do: 1.17
  defp winter_factor(month) when month in [3, 11], do: 1.08
  defp winter_factor(month) when month in [4, 10], do: 1.0
  defp winter_factor(_month), do: 0.94

  defp seasonal_temp(month) when month in [12, 1, 2], do: -2.0
  defp seasonal_temp(month) when month in [3, 11], do: 4.0
  defp seasonal_temp(month) when month in [4, 10], do: 9.0
  defp seasonal_temp(_month), do: 17.0

  # Kept for symmetry with the context: seeds never call it, but the alias
  # documents which context owns vehicle creation.
  @doc false
  def logbook, do: Logbook
end
