defmodule Chargelog.Fixtures do
  @moduledoc """
  Test fixtures: real records built through the same changesets the app uses, so
  the tests exercise the real validation and persistence paths.
  """

  alias Chargelog.{Accounts, Logbook, Repo}
  alias Chargelog.Logbook.{BatteryReading, ChargingSession, Drive, Vehicle, Vitals}

  @doc "Registers a user. The demo credential is available via `demo_user/0`."
  def user_fixture(attrs \\ %{}) do
    unique = System.unique_integer([:positive])

    attrs =
      Map.merge(
        %{
          email: "driver#{unique}@example.com",
          display_name: "Driver #{unique}",
          password: "cenius",
          password_confirmation: "cenius"
        },
        attrs
      )

    {:ok, user} = Accounts.register_user(attrs)
    user
  end

  @doc "The standard demo account, created through the real registration path."
  def demo_user(attrs \\ %{}) do
    if user = Accounts.get_user_by_email("cenius@cenius.ai") do
      user
    else
      user_fixture(Map.merge(%{email: "cenius@cenius.ai", display_name: "Cenius Demo"}, attrs))
    end
  end

  @doc "A non-admin member of an existing org (same password as the demo user)."
  def member_fixture(%Chargelog.Accounts.Org{} = org, attrs \\ %{}) do
    unique = System.unique_integer([:positive])

    attrs =
      Map.merge(
        %{
          email: "member#{unique}@example.com",
          password: "cenius",
          display_name: "Member #{unique}",
          role: :member
        },
        attrs
      )

    Accounts.ensure_member(org, attrs)
  end

  def vehicle_fixture(user, attrs \\ %{}) do
    unique = System.unique_integer([:positive])

    attrs =
      Map.merge(
        %{
          name: "Test Car #{unique}",
          model: "Tesla Model 3 Long Range",
          trim: "Dual Motor",
          plate: "EL #{unique}",
          battery_kwh: 75.0,
          rated_range_km: 602.0
        },
        attrs
      )

    {:ok, vehicle} = Logbook.create_vehicle(Chargelog.Scope.for_user(user), attrs)
    vehicle
  end

  def drive_fixture(user, vehicle, attrs \\ %{}) do
    attrs =
      Map.merge(
        %{
          vehicle_id: vehicle.id,
          started_at: DateTime.add(DateTime.utc_now(), -3600, :second),
          distance_km: 42.5,
          duration_min: 38,
          energy_kwh: 6.4,
          category: :road_trip,
          start_place: "Oslo",
          end_place: "Drøbak",
          outside_temp_c: 4.5
        },
        attrs
      )

    {:ok, drive} = Logbook.create_drive(Chargelog.Scope.for_user(user), attrs)
    Repo.preload(drive, :vehicle)
  end

  def charging_fixture(user, vehicle, attrs \\ %{}) do
    attrs =
      Map.merge(
        %{
          vehicle_id: vehicle.id,
          started_at: DateTime.add(DateTime.utc_now(), -7200, :second),
          kwh_added: 38.5,
          cost: 16.17,
          charger_type: :supercharger,
          location: "Tesla Supercharger — Lier",
          soc_start: 14,
          soc_end: 82
        },
        attrs
      )

    {:ok, session} = Logbook.create_charging_session(Chargelog.Scope.for_user(user), attrs)
    Repo.preload(session, :vehicle)
  end

  def battery_fixture(vehicle, attrs \\ %{}) do
    attrs =
      Map.merge(
        %{
          recorded_on: Date.utc_today(),
          rated_range_km: 580.0,
          capacity_kwh: 71.5,
          odometer_km: 12_400.0
        },
        attrs
      )

    {:ok, reading} = Logbook.create_battery_reading(vehicle, attrs)
    reading
  end

  def vitals_fixture(vehicle, attrs \\ %{}) do
    attrs =
      Map.merge(
        %{
          soc_percent: 61.0,
          range_km: 367.0,
          charging_state: :parked,
          charger_power_kw: 0.0,
          inside_temp_c: 19.0,
          outside_temp_c: 6.0,
          odometer_km: 12_400.0,
          speed_kmph: 0.0,
          locked: true
        },
        attrs
      )

    # Same stamping the app does: a vitals row belongs to the vehicle's org.
    %Vitals{vehicle_id: vehicle.id, org_id: vehicle.org_id}
    |> Vitals.changeset(attrs)
    |> Repo.insert!()
  end

  @doc "A garage with one car, three drives, two charging sessions and vitals."
  def garage_fixture(user) do
    vehicle = vehicle_fixture(user)
    drive_fixture(user, vehicle)
    drive_fixture(user, vehicle, %{distance_km: 6.4, duration_min: 18, energy_kwh: 0.95})
    drive_fixture(user, vehicle, %{distance_km: 178.4, duration_min: 121, energy_kwh: 26.5})
    charging_fixture(user, vehicle)
    charging_fixture(user, vehicle, %{kwh_added: 41.2, cost: 7.83, charger_type: :home})
    battery_fixture(vehicle)
    vitals_fixture(vehicle)
    vehicle
  end

  # Keeps the aliases used by typespecs/dialyzer honest.
  @doc false
  def schema_modules do
    [BatteryReading, ChargingSession, Drive, Vehicle, Vitals]
  end
end
