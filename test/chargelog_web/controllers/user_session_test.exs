defmodule ChargelogWeb.UserSessionTest do
  use ChargelogWeb.ConnCase, async: false

  import Chargelog.Fixtures

  setup do
    %{user: demo_user()}
  end

  describe "anonymous access" do
    test "the dashboard redirects to the login page", %{conn: conn} do
      conn = get(conn, "/")
      assert redirected_to(conn) == "/login"
    end

    test "every authenticated route redirects to the login page", %{conn: conn} do
      for path <- ["/drives", "/drives/new", "/charging", "/battery", "/vehicle"] do
        conn = get(conn, path)
        assert redirected_to(conn) == "/login", "expected #{path} to be gated"
      end
    end

    test "the login page shows the seeded demo credentials", %{conn: conn} do
      html = conn |> get("/login") |> html_response(200)

      assert html =~ "cenius@cenius.ai"
      assert html =~ "cenius"
      assert html =~ ~s{name="user[email]"}
      assert html =~ ~s{type="password"}
    end
  end

  describe "log in" do
    test "the demo credential signs in and lands on a data-rendering dashboard", %{
      conn: conn,
      user: user
    } do
      vehicle = garage_fixture(user)
      conn = log_in(conn, user)

      assert redirected_to(conn) == "/"
      assert get_session(conn, :user_id) == user.id

      dashboard = conn |> recycle() |> get("/") |> html_response(200)
      assert dashboard =~ "Every drive, every charge"
      assert dashboard =~ vehicle.name
      assert dashboard =~ "Distance logged"
    end

    test "a wrong password returns the form with a generic error", %{conn: conn, user: user} do
      html =
        conn
        |> log_in(user, "not-the-password")
        |> html_response(200)

      assert html =~ "That email and password do not match an account."
      assert html =~ user.email
      # Still the login page: no user id was put in the session.
      refute html =~ "Log out"
    end

    test "an unknown account gets the same message", %{conn: conn} do
      html =
        conn
        |> post("/login", %{"user" => %{"email" => "ghost@example.com", "password" => "cenius"}})
        |> html_response(200)

      assert html =~ "That email and password do not match an account."
    end
  end

  describe "registration" do
    test "creates an account, signs it in and shows the app", %{conn: conn} do
      conn =
        post(conn, "/register", %{
          "user" => %{
            "display_name" => "New Driver",
            "email" => "new.driver@example.com",
            "password" => "cenius",
            "password_confirmation" => "cenius"
          }
        })

      assert redirected_to(conn) == "/"
      assert Chargelog.Accounts.get_user_by_email("new.driver@example.com")
    end

    test "re-renders with errors for a duplicate address", %{conn: conn, user: user} do
      html =
        conn
        |> post("/register", %{
          "user" => %{
            "email" => user.email,
            "password" => "cenius",
            "password_confirmation" => "cenius"
          }
        })
        |> html_response(200)

      assert html =~ "is already registered"
    end
  end

  describe "log out" do
    test "clears the session and returns to the login page", %{conn: conn, user: user} do
      conn = conn |> log_in(user) |> recycle() |> delete("/logout")

      assert redirected_to(conn) == "/login"
      refute get_session(conn, :user_id)

      assert conn |> recycle() |> get("/drives") |> redirected_to() == "/login"
    end
  end

  describe "health" do
    test "answers 200 for uptime checks", %{conn: conn} do
      assert conn |> get("/health") |> text_response(200) == "ok"
    end
  end
end
