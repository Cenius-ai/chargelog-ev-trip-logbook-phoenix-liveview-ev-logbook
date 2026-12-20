defmodule ChargelogWeb.SessionController do
  @moduledoc """
  Email/password sign-in.

  These pages are plain HTML forms posting to the server, so logging in works
  with no JavaScript at all. A failed attempt returns the same generic message
  whichever half was wrong, keeps the typed email, and never says whether the
  account exists.
  """

  use ChargelogWeb, :controller

  alias Chargelog.Accounts
  import ChargelogWeb.UserAuth

  @error "That email and password do not match an account."

  def new(conn, _params) do
    conn
    |> assign(:page_title, "Log in")
    |> render(:new, email: "", error: nil)
  end

  def create(conn, %{"user" => %{"email" => email, "password" => password}}) do
    case Accounts.authenticate(email, password) do
      {:ok, user} ->
        conn
        |> put_flash(:info, "Signed in as #{user.display_name}.")
        |> log_in_user(user)

      :error ->
        conn
        |> put_flash(:error, @error)
        |> assign(:page_title, "Log in")
        |> render(:new, email: email, error: @error)
    end
  end

  def create(conn, _params) do
    conn
    |> put_flash(:error, "Enter your email and password to continue.")
    |> assign(:page_title, "Log in")
    |> render(:new, email: "", error: "Enter your email and password to continue.")
  end

  def delete(conn, _params) do
    conn
    |> put_flash(:info, "You have been signed out.")
    |> log_out_user()
    |> redirect(to: "/login")
  end
end
