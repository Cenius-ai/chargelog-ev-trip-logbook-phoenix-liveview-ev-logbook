defmodule ChargelogWeb.DriveLive.Index do
  @moduledoc """
  The drives list: every logged trip with its distance, duration and efficiency,
  filterable by car, category and place.
  """

  use ChargelogWeb, :live_view

  import ChargelogWeb.Format

  alias Chargelog.Logbook
  alias Chargelog.Logbook.Drive

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope

    {:ok,
     socket
     |> assign(:page_title, "Drives")
     |> assign(:active, :drives)
     |> assign(:vehicles, Logbook.list_vehicles(scope))
     |> assign(:filters, %{"q" => "", "vehicle" => "", "category" => ""})
     |> assign(:all_count, length(Logbook.list_drives(scope, limit: 1000)))
     |> load_drives()}
  end

  @impl true
  def handle_event("filter", %{"filters" => params}, socket) do
    {:noreply,
     socket
     |> assign(:filters, Map.merge(socket.assigns.filters, params))
     |> load_drives()}
  end

  def handle_event("clear_filters", _params, socket) do
    {:noreply,
     socket
     |> assign(:filters, %{"q" => "", "vehicle" => "", "category" => ""})
     |> load_drives()}
  end

  defp load_drives(socket) do
    filters = socket.assigns.filters

    drives =
      Logbook.list_drives(socket.assigns.current_scope,
        q: filters["q"],
        vehicle_id: filters["vehicle"],
        category: filters["category"]
      )

    total_km = Enum.reduce(drives, 0.0, &(&1.distance_km + &2))
    total_minutes = Enum.reduce(drives, 0, &(&1.duration_min + &2))
    total_kwh = Enum.reduce(drives, 0.0, &(&1.energy_kwh + &2))

    assign(socket,
      drives: drives,
      totals: %{
        count: length(drives),
        km: total_km,
        minutes: total_minutes,
        kwh: total_kwh,
        wh_km: if(total_km > 0, do: Float.round(total_kwh * 1000 / total_km, 1))
      }
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} active={@active}>
      <.page_head title="Drives" sub="Every trip you have logged, newest first.">
        <:actions>
          <a class="btn btn--primary" href={~p"/drives/new"}>
            <.icon name="plus" size="16" /> Log drive
          </a>
        </:actions>
      </.page_head>

      <form class="filters" phx-change="filter" phx-submit="filter" id="drive-filters" role="search">
        <div class="field field--inline">
          <label class="field__label" for="filter-q">Search places</label>
          <input
            class="input"
            type="search"
            id="filter-q"
            name="filters[q]"
            value={@filters["q"]}
            placeholder="e.g. Lillehammer"
            autocomplete="off"
          />
        </div>

        <div class="field field--inline">
          <label class="field__label" for="filter-vehicle">Vehicle</label>
          <select class="input select" id="filter-vehicle" name="filters[vehicle]">
            <option value="">All vehicles</option>
            <option
              :for={vehicle <- @vehicles}
              value={vehicle.id}
              selected={@filters["vehicle"] == to_string(vehicle.id)}
            >
              {vehicle.name}
            </option>
          </select>
        </div>

        <div class="field field--inline">
          <label class="field__label" for="filter-category">Category</label>
          <select class="input select" id="filter-category" name="filters[category]">
            <option value="">All categories</option>
            <option
              :for={category <- Drive.categories()}
              value={category}
              selected={@filters["category"] == to_string(category)}
            >
              {Drive.category_label(category)}
            </option>
          </select>
        </div>

        <button type="button" class="btn btn--ghost btn--sm" phx-click="clear_filters">
          Clear filters
        </button>
      </form>

      <p class="result-line" role="status">
        <span><strong>{@totals.count}</strong> drives</span>
        <span>{number(@totals.km, 1)} km</span>
        <span>{duration(@totals.minutes)}</span>
        <span>{number(@totals.wh_km, 1)} Wh/km average</span>
      </p>

      <.empty_state
        :if={@drives == [] and @all_count == 0}
        title="No drives yet"
        body="Log your first trip and Chargelog starts tracking distance, duration and efficiency."
        action_label="Log a drive"
        action_href={~p"/drives/new"}
      />

      <.empty_state
        :if={@drives == [] and @all_count > 0}
        title="No drives match those filters"
        body="Try a different place, car or category."
      >
        <button type="button" class="btn btn--primary" phx-click="clear_filters">
          Clear filters
        </button>
      </.empty_state>

      <ul :if={@drives != []} class="rows">
        <li :for={drive <- @drives} class="row">
          <span class="row__glyph" aria-hidden="true">→</span>
          <div class="row__main">
            <a class="row__title" href={~p"/drives/#{drive.id}"}>
              {drive.start_place} to {drive.end_place}
            </a>
            <p class="row__meta">
              {datetime(drive.started_at)} · {drive.vehicle && drive.vehicle.name} ·
              <.tag tone="neutral" label={Drive.category_label(drive.category)} />
            </p>
          </div>
          <dl class="row__stats">
            <div>
              <dt>Distance</dt>
              <dd>{number(drive.distance_km, 1)} km</dd>
            </div>
            <div>
              <dt>Duration</dt>
              <dd>{duration(drive.duration_min)}</dd>
            </div>
            <div>
              <dt>Efficiency</dt>
              <dd>{number(drive.avg_wh_per_km, 0)} Wh/km</dd>
            </div>
          </dl>
          <a
            class="row__cta"
            href={~p"/drives/#{drive.id}"}
            aria-label={"Open the drive to " <> drive.end_place}
          >
            <.icon name="arrow" size="18" />
          </a>
        </li>
      </ul>
    </Layouts.app>
    """
  end
end
