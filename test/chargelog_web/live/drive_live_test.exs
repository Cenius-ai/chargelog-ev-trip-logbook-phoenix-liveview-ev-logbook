defmodule ChargelogWeb.DriveLiveTest do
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

  test "the index lists the seeded drives with their efficiency", %{conn: conn, vehicle: vehicle} do
    {:ok, view, html} = live(conn, "/drives")

    assert html =~ "Drives"
    assert html =~ "Oslo to Drøbak"
    assert html =~ "Wh/km"
    assert has_element?(view, "#drive-filters")
    assert render(view) =~ vehicle.name
  end

  test "a drive row links to its detail page", %{conn: conn, user: user, vehicle: vehicle} do
    drive = drive_fixture(user, vehicle, %{start_place: "Sagene", end_place: "Skøyen"})

    {:ok, view, _html} = live(conn, "/drives")

    assert has_element?(view, "a[href='/drives/#{drive.id}']")

    {:ok, _show, show_html} = live(conn, "/drives/#{drive.id}")
    assert show_html =~ "Sagene"
    assert show_html =~ "Skøyen"
    assert show_html =~ "Efficiency"
  end

  test "the create form persists a drive and shows it after a reload", %{
    conn: conn,
    vehicle: vehicle
  } do
    {:ok, view, _html} = live(conn, "/drives/new")

    view
    |> form("#drive-form", %{
      "drive" => %{
        "vehicle_id" => Integer.to_string(vehicle.id),
        "started_at" => "2026-01-14T08:30",
        "start_place" => "Majorstuen",
        "end_place" => "Holmenkollen",
        "distance_km" => "11.4",
        "duration_min" => "22",
        "energy_kwh" => "1.74",
        "category" => "weekend"
      }
    })
    |> render_submit()

    drive = Logbook.list_drives(Scope.for_user(demo_user()), q: "holmen") |> List.first()
    assert_redirect(view, ~p"/drives/#{drive.id}")
    assert drive.start_place == "Majorstuen"
    assert drive.distance_km == 11.4
    assert drive.avg_wh_per_km == 152.6

    # Survives a full page reload.
    {:ok, _view, html} = live(conn, "/drives/#{drive.id}")
    assert html =~ "Holmenkollen"
    assert html =~ "11.4"
  end

  test "an invalid submit keeps the typed values and shows field errors", %{
    conn: conn,
    vehicle: vehicle
  } do
    {:ok, view, _html} = live(conn, "/drives/new")

    html =
      view
      |> form("#drive-form", %{
        "drive" => %{
          "vehicle_id" => Integer.to_string(vehicle.id),
          "started_at" => "2026-01-14T08:30",
          "start_place" => "Majorstuen",
          "end_place" => "Holmenkollen",
          "distance_km" => "0",
          "duration_min" => "0",
          "energy_kwh" => "1.0"
        }
      })
      |> render_submit()

    assert html =~ "must be greater than 0"
    assert html =~ "Majorstuen"
    assert Logbook.list_drives(Scope.for_user(demo_user()), q: "holmen") == []
  end

  test "a drive belonging to somebody else redirects instead of rendering", %{conn: conn} do
    other_user = user_fixture()
    other_vehicle = vehicle_fixture(other_user)
    foreign = drive_fixture(other_user, other_vehicle)

    assert {:error, {:live_redirect, %{to: "/drives"}}} = live(conn, "/drives/#{foreign.id}")
  end

  test "deleting a drive removes it", %{conn: conn, user: user, vehicle: vehicle} do
    drive = drive_fixture(user, vehicle, %{start_place: "Deleteme"})

    {:ok, view, _html} = live(conn, "/drives/#{drive.id}")
    view |> element("button[phx-click=delete]") |> render_click()

    assert_redirect(view, "/drives")
    assert is_nil(Repo.get(Chargelog.Logbook.Drive, drive.id))
  end

  test "filters narrow the list and clear again", %{conn: conn, user: user, vehicle: vehicle} do
    drive_fixture(user, vehicle, %{start_place: "Lillehammer"})
    drive_fixture(user, vehicle, %{start_place: "Bislett"})

    {:ok, view, _html} = live(conn, "/drives")

    html = view |> form("#drive-filters", %{"filters" => %{"q" => "lille"}}) |> render_change()
    assert html =~ "Lillehammer"
    refute html =~ "Bislett"

    html = render_click(view, "clear_filters")
    assert html =~ "Bislett"
  end
end
