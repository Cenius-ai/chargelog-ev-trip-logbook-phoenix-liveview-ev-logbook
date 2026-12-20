defmodule ChargelogWeb.BatteryLive do
  @moduledoc """
  Battery health: rated range month by month, the capacity trend behind it, and
  the raw samples the chart is drawn from.
  """

  use ChargelogWeb, :live_view

  import ChargelogWeb.Format

  alias Chargelog.{Logbook, Stats}

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope
    vehicles = Logbook.list_vehicles(scope)

    {:ok,
     socket
     |> assign(:page_title, "Battery health")
     |> assign(:active, :battery)
     |> assign(:vehicles, vehicles)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    vehicles = socket.assigns.vehicles

    vehicle =
      case params["vehicle"] do
        nil -> List.first(vehicles)
        id -> Logbook.get_vehicle(socket.assigns.current_scope, id) || List.first(vehicles)
      end

    report = vehicle && Stats.battery_series(vehicle, 18)

    {:noreply,
     socket
     |> assign(:vehicle, vehicle)
     |> assign(:report, report)
     |> assign(
       :page_title,
       if(vehicle, do: "Battery health · #{vehicle.name}", else: "Battery health")
     )}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} active={@active}>
      <.page_head
        title="Battery health"
        sub="Rated range on a full pack, month by month — the clearest signal of degradation."
      />

      <.empty_state
        :if={@vehicles == []}
        title="No vehicle to measure"
        body="Battery samples are recorded per vehicle. Seed data adds two demo cars with 18 months of history."
      />

      <div :if={@vehicles != []}>
        <nav class="tabs" aria-label="Vehicle">
          <.link
            :for={vehicle <- @vehicles}
            patch={~p"/battery?vehicle=#{vehicle.id}"}
            class={"tabs__tab #{if vehicle.id == @vehicle.id, do: "tabs__tab--active"}"}
            aria-current={if vehicle.id == @vehicle.id, do: "page", else: nil}
          >
            {vehicle.name}
          </.link>
        </nav>

        <section class="kpis" aria-label="Battery summary">
          <.stat
            label="Rated range today"
            value={number(@report.latest && @report.latest.range_km, 0)}
            unit="km"
            hint={if @report.latest, do: "measured " <> @report.latest.label, else: "no samples"}
          />
          <.stat
            label="Range lost"
            value={number(@report.degradation_percent, 1)}
            unit="%"
            hint={if @report.first, do: "since " <> @report.first.label, else: "—"}
          />
          <.stat
            label="Usable capacity"
            value={number(@report.latest && @report.latest.capacity_kwh, 1)}
            unit="kWh"
            hint={"pack started at " <> number(@vehicle.battery_kwh, 0) <> " kWh"}
          />
          <.stat
            label="Samples recorded"
            value={number(@report.readings, 0)}
            unit="months"
            hint="A sample is taken roughly monthly"
          />
        </section>

        <section class="card" aria-labelledby="degradation-title">
          <header class="card__head">
            <h2 class="card__title" id="degradation-title">Rated range over time</h2>
            <p class="card__sub">
              {@vehicle.name} · {@vehicle.model} · 18 month window
            </p>
          </header>
          <.line_chart
            id="degradation-chart"
            points={Enum.map(@report.points, &%{label: &1.label, value: &1.range_km})}
            unit="km"
            decimals={0}
            caption={"Rated range in kilometres for #{@vehicle.name}, month by month"}
          />
          <p class="card__foot">
            A healthy pack loses a few percent a year. Dips in cold months are chemistry, not damage —
            compare the same month year over year.
          </p>
        </section>

        <section class="card" aria-labelledby="capacity-title">
          <header class="card__head">
            <h2 class="card__title" id="capacity-title">Usable capacity</h2>
            <p class="card__sub">kWh available on a full pack, same window</p>
          </header>
          <.bar_chart
            id="capacity-chart"
            points={Enum.map(@report.points, &%{label: &1.label, value: &1.capacity_kwh})}
            unit="kWh"
            decimals={1}
            caption={"Usable battery capacity in kilowatt hours for #{@vehicle.name}"}
          />
        </section>

        <section class="card" aria-labelledby="samples-title">
          <header class="card__head">
            <h2 class="card__title" id="samples-title">Recorded samples</h2>
            <p class="card__sub">Every month Chargelog has a reading for</p>
          </header>

          <.empty_state
            :if={@report.points == []}
            title="No samples in this window"
            body="Run the seed or log a reading to populate the chart."
          />

          <ul class="rows rows--tight">
            <li :for={point <- Enum.reverse(@report.points)} class="row row--compact">
              <span class="row__glyph" aria-hidden="true">◆</span>
              <div class="row__main">
                <p class="row__title">{point.label}</p>
                <p class="row__meta">odometer {number(point.odometer_km, 0)} km</p>
              </div>
              <dl class="row__stats">
                <div>
                  <dt>Rated range</dt>
                  <dd>{number(point.range_km, 1)} km</dd>
                </div>
                <div>
                  <dt>Capacity</dt>
                  <dd>{number(point.capacity_kwh, 1)} kWh</dd>
                </div>
              </dl>
            </li>
          </ul>
        </section>
      </div>
    </Layouts.app>
    """
  end
end
