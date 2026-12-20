defmodule ChargelogWeb.ChargeLive.Show do
  @moduledoc """
  One charging session in full: where it happened, how much went in, what it
  cost, and the state of charge before and after.
  """

  use ChargelogWeb, :live_view

  import ChargelogWeb.Format

  alias Chargelog.Logbook
  alias Chargelog.Logbook.ChargingSession

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :active, :charging)}
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    case Logbook.get_charging_session(socket.assigns.current_scope, id) do
      nil ->
        {:noreply,
         socket
         |> put_flash(:error, "That charging session could not be found.")
         |> push_navigate(to: ~p"/charging")}

      session ->
        {:noreply,
         socket
         |> assign(:page_title, session.location)
         |> assign(:session, session)}
    end
  end

  @impl true
  def handle_event("delete", _params, socket) do
    case Logbook.delete_charging_session(socket.assigns.current_scope, socket.assigns.session) do
      {:ok, _session} ->
        {:noreply,
         socket
         |> put_flash(:info, "Charging session deleted.")
         |> push_navigate(to: ~p"/charging")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "That session could not be deleted.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} active={@active}>
      <nav class="crumbs" aria-label="Breadcrumb">
        <a class="link" href={~p"/charging"}>Charging</a>
        <span aria-hidden="true">/</span>
        <span aria-current="page">Session #{@session.id}</span>
      </nav>

      <.page_head title={@session.location} sub={datetime(@session.started_at)}>
        <:actions>
          <a class="btn btn--ghost" href={~p"/charging/#{@session.id}/edit"}>Edit session</a>
          <.danger_button
            label="Delete"
            event="delete"
            confirm="Delete this charging session? This cannot be undone."
          />
        </:actions>
      </.page_head>

      <section class="kpis" aria-label="Session metrics">
        <.stat label="Energy added" value={number(@session.kwh_added, 1)} unit="kWh" />
        <.stat
          label="Cost"
          value={money(@session.cost_cents)}
          hint={price_per_kwh(@session.cost_cents, @session.kwh_added) <> " per kWh"}
        />
        <.stat
          label="Charger"
          value={ChargingSession.charger_label(@session.charger_type)}
          hint="Type of connection used"
        />
        <.stat
          label="Charge gained"
          value={soc_gain(@session)}
          unit="points"
          hint={soc_range(@session)}
        />
      </section>

      <div class="grid-2">
        <section class="card" aria-labelledby="session-detail-title">
          <header class="card__head">
            <h2 class="card__title" id="session-detail-title">Session details</h2>
            <p class="card__sub">Everything recorded for this charge</p>
          </header>
          <dl class="facts">
            <div>
              <dt>Vehicle</dt>
              <dd>{@session.vehicle && @session.vehicle.name}</dd>
            </div>
            <div>
              <dt>Model</dt>
              <dd>{@session.vehicle && @session.vehicle.model}</dd>
            </div>
            <div>
              <dt>Started</dt>
              <dd>{datetime(@session.started_at)}</dd>
            </div>
            <div>
              <dt>Ended</dt>
              <dd>{datetime(@session.ended_at)}</dd>
            </div>
            <div>
              <dt>Duration</dt>
              <dd>{session_duration(@session)}</dd>
            </div>
            <div>
              <dt>Price per kWh</dt>
              <dd>{price_per_kwh(@session.cost_cents, @session.kwh_added)}</dd>
            </div>
          </dl>
        </section>

        <section class="card" aria-labelledby="soc-title">
          <header class="card__head">
            <h2 class="card__title" id="soc-title">State of charge</h2>
            <p class="card__sub">Before and after the session</p>
          </header>
          <div class="soc">
            <div class="soc__slot">
              <p class="soc__label">On arrival</p>
              <p class="soc__value">{soc(@session.soc_start)}</p>
              <div class="meter" role="presentation">
                <div
                  class="meter__fill meter__fill--soft"
                  style={"width: #{soc(@session.soc_start)}%"}
                >
                </div>
              </div>
            </div>
            <div class="soc__slot">
              <p class="soc__label">On departure</p>
              <p class="soc__value">{soc(@session.soc_end)}</p>
              <div class="meter" role="presentation">
                <div class="meter__fill" style={"width: #{soc(@session.soc_end)}%"}></div>
              </div>
            </div>
          </div>
          <p class="card__foot">
            {number(@session.kwh_added / 1.0, 1)} kWh added — about {number(
              estimated_range(@session),
              0
            )} km of rated range on {@session.vehicle && @session.vehicle.name}.
          </p>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp soc(nil), do: 0

  defp soc(value) when is_number(value),
    do: value |> Kernel.*(1.0) |> Float.round(0) |> trunc() |> min(100) |> max(0)

  defp soc_gain(%{soc_start: start, soc_end: finish})
       when is_number(start) and is_number(finish),
       do: "+#{finish - start}"

  defp soc_gain(_session), do: "—"

  defp soc_range(%{soc_start: start, soc_end: finish})
       when is_number(start) and is_number(finish),
       do: "#{start}% → #{finish}%"

  defp soc_range(_session), do: "Not recorded"

  defp session_duration(%{started_at: started, ended_at: ended})
       when not is_nil(started) and not is_nil(ended) do
    minutes = DateTime.diff(ended, started, :minute)
    if minutes > 0, do: ChargelogWeb.Format.duration(minutes), else: "—"
  end

  defp session_duration(_session), do: "—"

  defp estimated_range(%ChargingSession{
         kwh_added: kwh,
         vehicle: %{rated_range_km: range, battery_kwh: capacity}
       })
       when is_number(kwh) and is_number(range) and is_number(capacity) and capacity > 0 do
    kwh / capacity * range
  end

  defp estimated_range(_session), do: 0.0
end
