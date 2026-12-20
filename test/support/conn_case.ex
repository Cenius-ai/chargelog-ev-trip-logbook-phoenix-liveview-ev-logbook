defmodule ChargelogWeb.ConnCase do
  @moduledoc """
  Test case for anything that goes through a `Plug.Conn` (controllers and
  LiveViews).

  It sets up the SQL sandbox and offers `log_in/3`, which drives the real login
  form the same way a browser does.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      # The default endpoint for testing
      @endpoint ChargelogWeb.Endpoint

      use ChargelogWeb, :verified_routes

      import Plug.Conn
      import Phoenix.ConnTest
      import ChargelogWeb.ConnCase
      import Chargelog.Fixtures

      alias Chargelog.{Accounts, Logbook, Repo, Scope, Stats}

      @doc """
      Logs a user in by driving the real login form, exactly like a browser does.
      """
      def log_in(conn, user, password \\ "cenius") do
        login_page = get(conn, "/login")
        token = ChargelogWeb.ConnCase.token_from_html(login_page.resp_body)

        post(login_page, "/login", %{
          "user" => %{"email" => user.email, "password" => password},
          "_csrf_token" => token
        })
      end

      @doc "Puts the user id into the test session (for LiveView socket tests)."
      def put_user_session(conn, user) do
        conn
        |> Plug.Test.init_test_session(%{})
        |> put_session(:user_id, user.id)
        |> put_session(:live_socket_id, "users_sessions:#{user.id}")
      end
    end
  end

  setup tags do
    Chargelog.DataCase.setup_sandbox(tags)
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end

  @doc false
  def token_from_html(html) do
    case Regex.run(~r/name="_csrf_token" value="([^"]+)"/, html) do
      [_all, token] -> token
      _ -> raise "no CSRF token found in the rendered page"
    end
  end
end
