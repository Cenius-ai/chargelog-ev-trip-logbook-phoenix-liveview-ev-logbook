defmodule ChargelogWeb.RegistrationController do
  @moduledoc """
  Self-service account creation. The same page is used for the first run and for
  adding a second driver to the same machine.
  """

  use ChargelogWeb, :controller

  import Phoenix.Component, only: [to_form: 2]

  alias Chargelog.Accounts
  import ChargelogWeb.UserAuth

  def new(conn, _params) do
    conn
    |> assign(:page_title, "Create an account")
    |> render(:new, form: empty_form(), trigger_action: nil)
  end

  def create(conn, %{"user" => params}) do
    case Accounts.register_user(params) do
      {:ok, user} ->
        conn
        |> put_flash(:info, "Welcome, #{user.display_name}. Your logbook is ready.")
        |> log_in_user(user)

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_flash(:error, "Please check the highlighted fields.")
        |> assign(:page_title, "Create an account")
        |> render(:new, form: to_form(changeset, action: :insert), trigger_action: nil)
    end
  end

  def create(conn, _params) do
    conn
    |> put_flash(:error, "Please fill in the form.")
    |> assign(:page_title, "Create an account")
    |> render(:new, form: empty_form(), trigger_action: nil)
  end

  defp empty_form do
    to_form(
      %{"email" => "", "display_name" => "", "password" => "", "password_confirmation" => ""},
      as: :user
    )
  end
end
