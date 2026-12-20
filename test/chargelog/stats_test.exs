defmodule Chargelog.StatsTest do
  use Chargelog.DataCase, async: false

  import Chargelog.Fixtures

  alias Chargelog.{Scope, Stats}

  setup do
    user = user_fixture()
    vehicle = vehicle_fixture(user)
    scope = Scope.for_user(user)
    %{user: user, vehicle: vehicle, scope: scope}
  end

  test "dashboard totals come from stored rows", %{user: user, vehicle: vehicle, scope: scope} do
    drive_fixture(user, vehicle, %{distance_km: 10.0, duration_min: 20, energy_kwh: 1.5})
    drive_fixture(user, vehicle, %{distance_km: 30.0, duration_min: 40, energy_kwh: 4.5})
    charging_fixture(user, vehicle, %{kwh_added: 20.0, cost: 5.0})

    summary = Stats.dashboard(scope)

    assert summary.drives.count == 2
    assert summary.drives.distance_km == 40.0
    assert summary.drives.minutes == 60
    assert summary.drives.avg_wh_km == 150.0
    assert summary.charging.count == 1
    assert summary.charging.cost_cents == 500
    assert summary.charging.avg_price_per_kwh == 0.25
  end

  test "an empty garage returns zeros instead of nil", %{scope: scope} do
    summary = Stats.dashboard(scope)

    assert summary.drives.count == 0
    assert summary.drives.avg_wh_km == nil
    assert summary.charging.cost_cents == 0
    assert summary.recent.delta_percent == nil
  end

  test "monthly efficiency averages per month and leaves gaps as nil", %{
    user: user,
    vehicle: vehicle,
    scope: scope
  } do
    now = DateTime.utc_now()

    drive_fixture(user, vehicle, %{
      started_at: now,
      distance_km: 100.0,
      duration_min: 60,
      energy_kwh: 15.0
    })

    series = Stats.monthly_efficiency(scope, 3)

    assert length(series) == 3
    assert List.last(series).value == 150.0
    # Months without drives are gaps, not fabricated zeros.
    assert Enum.at(series, 0).value == nil
    assert Enum.at(series, 0).label =~ ~r/^[A-Z][a-z]{2} \d{2}$/
  end

  test "battery series reports degradation between first and last sample", %{
    vehicle: vehicle
  } do
    today = Date.utc_today()
    battery_fixture(vehicle, %{recorded_on: Date.add(today, -60), rated_range_km: 600.0})
    battery_fixture(vehicle, %{recorded_on: today, rated_range_km: 570.0})

    report = Stats.battery_series(vehicle, 18)

    assert report.readings == 2
    assert length(report.points) == 2
    assert report.degradation_percent == 5.0
    assert report.latest.range_km == 570.0
  end

  test "a vehicle with no samples reports no degradation", %{vehicle: vehicle} do
    report = Stats.battery_series(vehicle, 18)

    assert report.points == []
    assert report.degradation_percent == nil
  end

  test "charger breakdown groups by type", %{user: user, vehicle: vehicle, scope: scope} do
    charging_fixture(user, vehicle, %{charger_type: :home, kwh_added: 10.0, cost: 2.0})
    charging_fixture(user, vehicle, %{charger_type: :supercharger, kwh_added: 30.0, cost: 12.0})

    breakdown = Stats.charger_breakdown(scope)

    assert [%{type: :supercharger, kwh: 30.0}, %{type: :home, kwh: 10.0}] = breakdown
  end

  test "by_vehicle lists every car even without drives", %{scope: scope} do
    # Registering an account creates a starter car; the fixture adds a second.
    entries = Stats.by_vehicle(scope)
    assert length(entries) == 2

    for entry <- entries do
      assert entry.drives == 0
      assert entry.distance_km == 0.0
      assert entry.avg_wh_km == nil
    end
  end
end
