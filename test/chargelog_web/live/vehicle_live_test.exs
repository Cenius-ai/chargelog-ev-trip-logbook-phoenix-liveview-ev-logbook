defmodule ChargelogWeb.VehicleLiveTest do
  use ChargelogWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Chargelog.Fixtures

  alias Chargelog.{Logbook, Scope}

  setup %{conn: conn} do
    user = demo_user()
    vehicle = garage_fixture(user)

    %{
      conn: put_user_session(conn, user),
      user: user,
      vehicle: vehicle,
      scope: Scope.for_user(user)
    }
  end

  test "renders the persisted state on the first paint", %{conn: conn, vehicle: vehicle} do
    {:ok, view, html} = live(conn, "/vehicle?vehicle=#{vehicle.id}")

    assert html =~ "Telemetry stream"
    assert html =~ "Vehicle state"
    assert html =~ "Parked"
    assert has_element?(view, "button", "Start charging")
  end

  test "starting to charge persists and is reflected after a reload", %{
    conn: conn,
    vehicle: vehicle,
    scope: scope
  } do
    {:ok, view, _html} = live(conn, "/vehicle?vehicle=#{vehicle.id}")

    view |> element("button", "Start charging") |> render_click()

    assert Logbook.get_vitals(scope, vehicle.id).charging_state == :charging

    {:ok, _view, html} = live(conn, "/vehicle?vehicle=#{vehicle.id}")
    assert html =~ "Charging"
    assert has_element?(_view, "button", "Stop charging")
  end

  test "a live broadcast updates the panel", %{conn: conn, vehicle: vehicle} do
    {:ok, view, _html} = live(conn, "/vehicle?vehicle=#{vehicle.id}")

    payload = %{
      vehicle_id: vehicle.id,
      vehicle_name: vehicle.name,
      model: vehicle.model,
      soc_percent: 88.0,
      range_km: 529.0,
      charging_state: :charging,
      charger_power_kw: 11.0,
      inside_temp_c: 21.0,
      outside_temp_c: 3.0,
      speed_kmph: 0.0,
      odometer_km: 12_500.0,
      locked: true,
      updated_at: DateTime.utc_now()
    }

    Phoenix.PubSub.broadcast(
      Chargelog.PubSub,
      Chargelog.Telemetry.Simulator.topic(vehicle.id),
      {:vitals, payload}
    )

    html = render(view)
    assert html =~ "88"
    assert html =~ "529"
  end

  test "the battery page renders the degradation chart", %{conn: conn, vehicle: vehicle} do
    {:ok, _view, html} = live(conn, "/battery?vehicle=#{vehicle.id}")

    assert html =~ "Battery health"
    assert html =~ "Rated range over time"
    assert html =~ "id=\"degradation-chart\""
  end

  test "the dashboard renders totals and the live panel", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/")

    assert html =~ "Distance logged"
    assert html =~ "Efficiency trend"
    assert html =~ "Live vehicles"
    assert html =~ "Garage"
  end
end
