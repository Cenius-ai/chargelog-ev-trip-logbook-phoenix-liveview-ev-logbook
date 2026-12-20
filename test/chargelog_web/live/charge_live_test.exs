defmodule ChargelogWeb.ChargeLiveTest do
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

  test "the index shows sessions, totals and the charger mix", %{conn: conn} do
    {:ok, view, html} = live(conn, "/charging")

    assert html =~ "Charging"
    assert html =~ "Tesla Supercharger — Lier"
    assert html =~ "Charger mix"
    assert has_element?(view, "#charge-filters")
  end

  test "the create form persists kWh and integer cents", %{
    conn: conn,
    vehicle: vehicle
  } do
    {:ok, view, _html} = live(conn, "/charging/new")

    view
    |> form("#charge-form", %{
      "charging_session" => %{
        "vehicle_id" => Integer.to_string(vehicle.id),
        "charger_type" => "home",
        "location" => "Home garage",
        "started_at" => "2026-01-15T19:00",
        "kwh_added" => "32.5",
        "cost" => "6.83",
        "soc_start" => "25",
        "soc_end" => "78"
      }
    })
    |> render_submit()

    session =
      Logbook.list_charging_sessions(Scope.for_user(demo_user()), q: "home garage")
      |> List.first()

    assert session.kwh_added == 32.5
    assert session.cost_cents == 683
    assert session.soc_start == 25

    assert_redirect(view, ~p"/charging/#{session.id}")

    {:ok, _view, html} = live(conn, "/charging/#{session.id}")
    assert html =~ "Home garage"
    assert html =~ "32.5"
    assert html =~ "€6.83"
  end

  test "a session belonging to somebody else is not reachable", %{conn: conn} do
    other_user = user_fixture()
    other_vehicle = vehicle_fixture(other_user)
    foreign = charging_fixture(other_user, other_vehicle)

    assert {:error, {:live_redirect, %{to: "/charging"}}} = live(conn, "/charging/#{foreign.id}")
  end

  test "deleting a session removes it", %{conn: conn, user: user, vehicle: vehicle} do
    session = charging_fixture(user, vehicle)

    {:ok, view, _html} = live(conn, "/charging/#{session.id}")
    view |> element("button[phx-click=delete]") |> render_click()

    assert_redirect(view, "/charging")
    assert is_nil(Repo.get(Chargelog.Logbook.ChargingSession, session.id))
  end
end
