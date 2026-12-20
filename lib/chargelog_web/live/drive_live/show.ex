defmodule ChargelogWeb.DriveLive.Show do
  @moduledoc """
  One drive in full: the two places, when it happened, and the numbers that came
  out of it. A missing or foreign id redirects instead of rendering.
  """

  use ChargelogWeb, :live_view

  import ChargelogWeb.Format

  alias Chargelog.Logbook
  alias Chargelog.Logbook.Drive

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :active, :drives)}
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    case Logbook.get_drive(socket.assigns.current_scope, id) do
      nil ->
        {:noreply,
         socket
         |> put_flash(:error, "That drive could not be found.")
         |> push_navigate(to: ~p"/drives")}

      drive ->
        {:noreply,
         socket
         |> assign(:page_title, "#{drive.start_place} to #{drive.end_place}")
         |> assign(:drive, drive)}
    end
  end

  @impl true
  def handle_event("delete", _params, socket) do
    case Logbook.delete_drive(socket.assigns.current_scope, socket.assigns.drive) do
      {:ok, _drive} ->
        {:noreply,
         socket
         |> put_flash(:info, "Drive deleted.")
         |> push_navigate(to: ~p"/drives")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "That drive could not be deleted.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} active={@active}>
      <nav class="crumbs" aria-label="Breadcrumb">
        <a class="link" href={~p"/drives"}>Drives</a>
        <span aria-hidden="true">/</span>
        <span aria-current="page">Drive #{@drive.id}</span>
      </nav>

      <.page_head
        title={"#{@drive.start_place} to #{@drive.end_place}"}
        sub={datetime(@drive.started_at)}
      >
        <:actions>
          <a class="btn btn--ghost" href={~p"/drives/#{@drive.id}/edit"}>Edit drive</a>
          <.danger_button
            label="Delete"
            event="delete"
            confirm="Delete this drive? This cannot be undone."
          />
        </:actions>
      </.page_head>

      <section class="kpis" aria-label="Drive metrics">
        <.stat label="Distance" value={number(@drive.distance_km, 1)} unit="km" />
        <.stat
          label="Duration"
          value={duration(@drive.duration_min)}
          hint={"avg " <> number(@drive.avg_speed_kmh, 1) <> " km/h"}
        />
        <.stat label="Energy used" value={number(@drive.energy_kwh, 2)} unit="kWh" />
        <.stat label="Efficiency" value={number(@drive.avg_wh_per_km, 1)} unit="Wh/km" />
      </section>

      <div class="grid-2">
        <section class="card" aria-labelledby="route-title">
          <header class="card__head">
            <h2 class="card__title" id="route-title">Route</h2>
            <p class="card__sub">As recorded at the time of the drive</p>
          </header>
          <ol class="timeline">
            <li class="timeline__stop">
              <span class="timeline__glyph" aria-hidden="true">◆</span>
              <div>
                <p class="timeline__label">Start</p>
                <p class="timeline__place">{@drive.start_place}</p>
                <p class="timeline__meta">{datetime(@drive.started_at)}</p>
              </div>
            </li>
            <li class="timeline__stop">
              <span class="timeline__glyph timeline__glyph--accent" aria-hidden="true">→</span>
              <div>
                <p class="timeline__label">Arrival</p>
                <p class="timeline__place">{@drive.end_place}</p>
                <p class="timeline__meta">{number(@drive.distance_km, 1)} km later</p>
              </div>
            </li>
          </ol>
        </section>

        <section class="card" aria-labelledby="detail-title">
          <header class="card__head">
            <h2 class="card__title" id="detail-title">Details</h2>
            <p class="card__sub">Vehicle, conditions and notes</p>
          </header>
          <dl class="facts">
            <div>
              <dt>Vehicle</dt>
              <dd>{@drive.vehicle && @drive.vehicle.name}</dd>
            </div>
            <div>
              <dt>Model</dt>
              <dd>{@drive.vehicle && @drive.vehicle.model}</dd>
            </div>
            <div>
              <dt>Category</dt>
              <dd>{Drive.category_label(@drive.category)}</dd>
            </div>
            <div>
              <dt>Outside temperature</dt>
              <dd>{temperature(@drive.outside_temp_c)}</dd>
            </div>
            <div>
              <dt>Average speed</dt>
              <dd>{number(@drive.avg_speed_kmh, 1)} km/h</dd>
            </div>
            <div>
              <dt>Logged</dt>
              <dd>{date(@drive.inserted_at)}</dd>
            </div>
          </dl>
          <div :if={@drive.notes} class="note">
            <p class="note__label">Notes</p>
            <p class="note__body">{@drive.notes}</p>
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp temperature(nil), do: "—"
  defp temperature(value), do: number(value, 1) <> " °C"
end
