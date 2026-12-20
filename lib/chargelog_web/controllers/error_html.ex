defmodule ChargelogWeb.ErrorHTML do
  @moduledoc """
  Error pages. They keep the product's shell and voice: a plain sentence, the
  status code, and a way back into the app.
  """

  use ChargelogWeb, :html

  def render("404.html", assigns) do
    assigns = Map.put(assigns, :status, "404")

    error_page(
      assigns,
      "That page does not exist",
      "The link may be out of date, or the row was deleted."
    )
  end

  def render("500.html", assigns) do
    assigns = Map.put(assigns, :status, "500")

    error_page(
      assigns,
      "Something went wrong on our side",
      "The error was logged. Try again in a moment."
    )
  end

  def render(template, assigns) do
    assigns =
      Map.put(assigns, :status, Phoenix.Controller.status_message_from_template(template))

    error_page(assigns, "Request failed", "Please go back and try again.")
  end

  defp error_page(assigns, title, body) do
    assigns = assigns |> Map.put(:title, title) |> Map.put(:body, body)

    ~H"""
    <div class="public">
      <header class="public__bar">
        <a class="brand" href={~p"/"}>
          <span class="brand__mark" aria-hidden="true">◆</span>
          <span class="brand__text">
            <span class="brand__name">Chargelog</span>
            <span class="brand__sub">EV logbook</span>
          </span>
        </a>
      </header>
      <main id="main" class="public__main">
        <section class="error-page">
          <p class="error-page__code">{@status}</p>
          <h1 class="error-page__title">{@title}</h1>
          <p class="error-page__body">{@body}</p>
          <a class="btn btn--primary" href={~p"/"}>Back to the dashboard</a>
        </section>
      </main>
    </div>
    """
  end
end
