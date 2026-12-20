defmodule ChargelogWeb.UserAuth do
  @moduledoc """
  Session handling: who is signed in, and how the app answers when nobody is.

  The session stores only the user id in a signed cookie; every request
  re-loads the user from the database, and every context call is scoped to
  that user. LiveViews get the same identity through `on_mount/4`.
  """

  import Plug.Conn
  import Phoenix.Controller

  alias Chargelog.Accounts
  alias Chargelog.Scope

  @doc "Loads the signed-in user (if any) into `conn.assigns`."
  def fetch_current_user(conn, _opts) do
    user = Accounts.get_user(get_session(conn, :user_id))

    conn
    |> assign(:current_user, user)
    |> assign(:current_scope, Scope.for_user(user))
  end

  @doc "Halts with a redirect to the login page when the visitor is anonymous."
  def require_authenticated_user(conn, _opts) do
    if conn.assigns[:current_user] do
      conn
    else
      conn
      |> put_flash(:error, "Please log in to continue.")
      |> redirect(to: "/login")
      |> halt()
    end
  end

  @doc "Sends an already signed-in visitor to the dashboard."
  def redirect_if_user_is_authenticated(conn, _opts) do
    if conn.assigns[:current_user] do
      conn
      |> redirect(to: "/")
      |> halt()
    else
      conn
    end
  end

  @doc """
  Signs a user in: rotates the session id (no fixation), stores the id and
  disconnects any other socket for this account.
  """
  def log_in_user(conn, user) do
    conn
    |> renew_session()
    |> put_session(:user_id, user.id)
    |> put_session(:live_socket_id, "users_sessions:#{user.id}")
    |> redirect(to: "/")
  end

  @doc "Signs the current user out and drops the cookie server-side."
  def log_out_user(conn) do
    if live_socket_id = get_session(conn, :live_socket_id) do
      ChargelogWeb.Endpoint.broadcast(live_socket_id, "disconnect", %{})
    end

    conn
    |> renew_session()
    |> delete_session(:user_id)
    |> delete_session(:live_socket_id)
    |> configure_session(drop: true)
  end

  defp renew_session(conn) do
    conn
    |> configure_session(renew: true)
    |> clear_session()
  end

  ## LiveView hooks

  @doc """
  LiveView `on_mount` hook.

  `:ensure_authenticated` requires a signed-in user, `:redirect_if_authenticated`
  keeps signed-in visitors off the login pages, and `:mount_current_user` only
  loads the identity.
  """
  def on_mount(:ensure_authenticated, _params, session, socket) do
    socket = assign_current_user(socket, session)

    if socket.assigns[:current_user] do
      {:cont, socket}
    else
      {:halt,
       socket
       |> Phoenix.LiveView.put_flash(:error, "Please log in to continue.")
       |> Phoenix.LiveView.redirect(to: "/login")}
    end
  end

  def on_mount(:redirect_if_authenticated, _params, session, socket) do
    socket = assign_current_user(socket, session)

    if socket.assigns[:current_user] do
      {:halt, Phoenix.LiveView.redirect(socket, to: "/")}
    else
      {:cont, socket}
    end
  end

  def on_mount(:mount_current_user, _params, session, socket) do
    {:cont, assign_current_user(socket, session)}
  end

  defp assign_current_user(socket, session) do
    user = Accounts.get_user(session["user_id"])

    socket
    |> Phoenix.Component.assign_new(:current_user, fn -> user end)
    |> Phoenix.Component.assign_new(:current_scope, fn -> Scope.for_user(user) end)
  end
end
