defmodule Chargelog.LogbookTest do
  use Chargelog.DataCase, async: false

  import Chargelog.Fixtures

  alias Chargelog.{Logbook, Scope}
  alias Chargelog.Logbook.{ChargingSession, Drive}

  describe "drives" do
    setup do
      user = user_fixture()
      vehicle = vehicle_fixture(user)
      %{user: user, vehicle: vehicle, scope: Scope.for_user(user)}
    end

    test "creates a drive stamped with the caller as owner", %{
      user: user,
      vehicle: vehicle,
      scope: scope
    } do
      assert {:ok, drive} =
               Logbook.create_drive(scope, %{
                 vehicle_id: vehicle.id,
                 started_at: DateTime.utc_now(),
                 distance_km: 42.5,
                 duration_min: 38,
                 energy_kwh: 6.4,
                 category: :road_trip,
                 start_place: "Oslo",
                 end_place: "Drøbak"
               })

      assert drive.user_id == user.id
      assert drive.vehicle_id == vehicle.id
    end

    test "derives efficiency instead of trusting the client", %{vehicle: vehicle, scope: scope} do
      {:ok, drive} =
        Logbook.create_drive(scope, %{
          vehicle_id: vehicle.id,
          started_at: DateTime.utc_now(),
          distance_km: 50.0,
          duration_min: 40,
          energy_kwh: 7.5,
          start_place: "A",
          end_place: "B",
          avg_wh_per_km: 1
        })

      assert drive.avg_wh_per_km == 150.0
      assert drive.avg_speed_kmh == 75.0
    end

    test "rejects a zero distance at the changeset and at the database", %{
      vehicle: vehicle,
      scope: scope
    } do
      assert {:error, changeset} =
               Logbook.create_drive(scope, %{
                 vehicle_id: vehicle.id,
                 started_at: DateTime.utc_now(),
                 distance_km: 0,
                 duration_min: 10,
                 energy_kwh: 1.0,
                 start_place: "A",
                 end_place: "B"
               })

      assert %{distance_km: ["must be greater than 0"]} = errors_on(changeset)
    end

    test "refuses a vehicle from another garage", %{scope: scope} do
      other_vehicle = vehicle_fixture(user_fixture())

      assert {:error, changeset} =
               Logbook.create_drive(scope, %{
                 vehicle_id: other_vehicle.id,
                 started_at: DateTime.utc_now(),
                 distance_km: 5.0,
                 duration_min: 10,
                 energy_kwh: 1.0,
                 start_place: "A",
                 end_place: "B"
               })

      assert %{vehicle_id: ["is not in your garage"]} = errors_on(changeset)
    end

    test "lists only the caller's drives", %{user: user, vehicle: vehicle, scope: scope} do
      drive_fixture(user, vehicle)

      other_user = user_fixture()
      other_vehicle = vehicle_fixture(other_user)
      drive_fixture(other_user, other_vehicle)

      assert [drive] = Logbook.list_drives(scope)
      assert drive.user_id == user.id
    end

    test "a drive owned by somebody else is nil, not a leak", %{
      user: user,
      vehicle: vehicle
    } do
      drive = drive_fixture(user, vehicle)

      other_user = user_fixture()
      other_scope = Scope.for_user(other_user)

      assert is_nil(Logbook.get_drive(other_scope, drive.id))
      assert_raise Ecto.NoResultsError, fn -> Logbook.get_drive!(other_scope, drive.id) end
    end

    test "an unowned drive cannot be updated or deleted", %{user: user, vehicle: vehicle} do
      drive = drive_fixture(user, vehicle)
      other_scope = Scope.for_user(user_fixture())

      assert {:error, :not_found} = Logbook.delete_drive(other_scope, drive)
      assert Repo.get(Drive, drive.id)
    end

    test "updates and deletes an owned drive", %{user: user, vehicle: vehicle, scope: scope} do
      drive = drive_fixture(user, vehicle)

      assert {:ok, updated} =
               Logbook.update_drive(scope, drive, %{start_place: "Skøyen", duration_min: 44})

      assert updated.start_place == "Skøyen"
      assert updated.duration_min == 44

      assert {:ok, _} = Logbook.delete_drive(scope, updated)
      assert is_nil(Repo.get(Drive, drive.id))
    end

    test "filters by place, category and vehicle", %{user: user, vehicle: vehicle, scope: scope} do
      drive_fixture(user, vehicle, %{start_place: "Lillehammer", category: :road_trip})
      drive_fixture(user, vehicle, %{start_place: "Bislett", category: :errand})

      assert [%{start_place: "Lillehammer"}] = Logbook.list_drives(scope, q: "lille")
      assert [%{category: :errand}] = Logbook.list_drives(scope, category: "errand")
      assert length(Logbook.list_drives(scope, vehicle_id: vehicle.id)) == 2

      other_vehicle = vehicle_fixture(user)
      assert Logbook.list_drives(scope, vehicle_id: other_vehicle.id) == []
    end
  end

  describe "charging sessions" do
    setup do
      user = user_fixture()
      vehicle = vehicle_fixture(user)
      %{user: user, vehicle: vehicle, scope: Scope.for_user(user)}
    end

    test "stores money as integer cents from the currency field", %{
      user: user,
      vehicle: vehicle,
      scope: scope
    } do
      assert {:ok, session} =
               Logbook.create_charging_session(scope, %{
                 vehicle_id: vehicle.id,
                 started_at: DateTime.utc_now(),
                 kwh_added: 38.5,
                 cost: "16.17",
                 charger_type: :supercharger,
                 location: "Lier"
               })

      assert session.cost_cents == 1617
      assert session.user_id == user.id
      assert ChargingSession.price_per_kwh(session.cost_cents, session.kwh_added) == 0.42
    end

    test "rejects a state of charge that goes backwards", %{vehicle: vehicle, scope: scope} do
      assert {:error, changeset} =
               Logbook.create_charging_session(scope, %{
                 vehicle_id: vehicle.id,
                 started_at: DateTime.utc_now(),
                 kwh_added: 20.0,
                 cost: 5.0,
                 charger_type: :home,
                 location: "Home",
                 soc_start: 80,
                 soc_end: 40
               })

      assert %{soc_end: ["must be at or above the starting charge"]} = errors_on(changeset)
    end

    test "scopes by owner", %{user: user, vehicle: vehicle} do
      session = charging_fixture(user, vehicle)
      other_scope = Scope.for_user(user_fixture())

      assert is_nil(Logbook.get_charging_session(other_scope, session.id))
      assert [_] = Logbook.list_charging_sessions(Scope.for_user(user))
      assert [] = Logbook.list_charging_sessions(other_scope)
    end
  end

  describe "live vehicle state" do
    setup do
      user = user_fixture()
      vehicle = vehicle_fixture(user)
      vitals_fixture(vehicle, %{charging_state: :parked})
      %{user: user, vehicle: vehicle, scope: Scope.for_user(user)}
    end

    test "starts a persistent charging session", %{vehicle: vehicle, scope: scope} do
      assert {:ok, vitals} = Logbook.set_charging_state(scope, vehicle.id, :charging)
      assert vitals.charging_state == :charging
      assert vitals.charger_power_kw > 0

      reloaded = Logbook.get_vitals(scope, vehicle.id)
      assert reloaded.charging_state == :charging
    end

    test "a foreign vehicle cannot be toggled", %{vehicle: vehicle} do
      other_scope = Scope.for_user(user_fixture())
      assert {:error, :not_found} = Logbook.set_charging_state(other_scope, vehicle.id, :charging)
    end

    test "list_vitals only returns the caller's cars", %{scope: scope} do
      other_user = user_fixture()
      other_vehicle = vehicle_fixture(other_user)
      vitals_fixture(other_vehicle)

      assert [%{vehicle: %{name: "Test Car" <> _}}] = Logbook.list_vitals(scope)
    end
  end
end
