defmodule ChargelogWeb.DashboardLive do
  @moduledoc """
  The front door: lifetime totals, the efficiency trend, battery health, the live
  state of every car and the most recent activity.

  Everything is loaded in `mount/3` unconditionally, so the first (disconnected)
  render already contains real seeded data.
  """

  use ChargelogWeb, :live_view

  import ChargelogWeb.Format

  alias Chargelog.{Logbook, Stats}
  alias Chargelog.Telemetry.Simulator

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope
    vehicles = Logbook.list_vehicles(scope)
    primary = List.first(vehicles)

    if connected?(socket) do
      Enum.each(vehicles, &Phoenix.PubSub.subscribe(Chargelog.PubSub, Simulator.topic(&1.id)))
    end

    {:ok,
     socket
     |> assign(:page_title, "Dashboard")
     |> assign(:active, :dashboard)
     |> assign(:vehicles, vehicles)
     |> assign(:summary, Stats.dashboard(scope))
     |> assign(:efficiency, Stats.monthly_efficiency(scope, 8))
     |> assign(:spend, Stats.monthly_spend(scope, 8))
     |> assign(:recent_drives, Logbook.recent_drives(scope, 6))
     |> assign(:recent_charging, Logbook.recent_charging_sessions(scope, 5))
     |> assign(:by_vehicle, Stats.by_vehicle(scope))
     |> assign(:vitals, Logbook.list_vitals(scope))
     |> assign(:battery, primary && Stats.battery_series(primary, 18))}
  end

  @impl true
  def handle_info({:vitals, payload}, socket) do
    vitals =
      Enum.map(socket.assigns.vitals, fn row ->
        if row.vehicle_id == payload.vehicle_id, do: Map.merge(row, payload), else: row
      end)

    {:noreply, assign(socket, :vitals, vitals)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} active={@active}>
      <.page_head title="Dashboard" sub="Every drive, every charge, every cell — in one place.">
        <:actions>
          <a class="btn btn--ghost" href={~p"/charging/new"}>
            <.icon name="bolt" size="16" /> Add charging
          </a>
          <a class="btn btn--primary" href={~p"/drives/new"}>
            <.icon name="plus" size="16" /> Log drive
          </a>
        </:actions>
      </.page_head>

      <section class="kpis" aria-label="Lifetime totals">
        <.stat
          label="Distance logged"
          value={number(@summary.drives.distance_km, 0)}
          unit="km"
          delta={@summary.recent.delta_percent}
          delta_label={"last 30 days · " <> number(@summary.recent.distance_km, 0) <> " km vs " <> number(@summary.recent.previous_km, 0) <> " km"}
        />
        <.stat
          label="Drives"
          value={number(@summary.drives.count, 0)}
          unit="logged"
          hint={duration(@summary.drives.minutes) <> " behind the wheel"}
        />
        <.stat
          label="Average efficiency"
          value={number(@summary.drives.avg_wh_km, 1)}
          unit="Wh/km"
          hint={number(@summary.drives.energy_kwh, 0) <> " kWh used"}
        />
        <.stat
          label="Charging spend"
          value={money(@summary.charging.cost_cents)}
          hint={number(@summary.charging.kwh, 0) <> " kWh added · " <> price_per_kwh(@summary.charging.cost_cents, @summary.charging.kwh) <> "/kWh"}
        />
      </section>

      <div class="grid-2">
        <section class="card" aria-labelledby="efficiency-title">
          <header class="card__head">
            <h2 class="card__title" id="efficiency-title">Efficiency trend</h2>
            <p class="card__sub">Average Wh/km per month</p>
          </header>
          <.bar_chart
            id="efficiency-chart"
            points={Enum.map(@efficiency, &%{label: &1.label, value: &1.value})}
            unit="Wh/km"
            decimals={0}
            caption="Average energy consumption in watt-hours per kilometre, month by month"
          />
          <p class="card__foot">
            Cold months cost more energy per kilometre — the line is expected to rise in winter.
          </p>
        </section>

        <section class="card" aria-labelledby="battery-title">
          <header class="card__head">
            <h2 class="card__title" id="battery-title">Battery health</h2>
            <p class="card__sub">
              {if @battery && @battery.vehicle, do: @battery.vehicle.name, else: "No vehicle yet"}
            </p>
          </header>
          <.line_chart
            :if={@battery}
            id="battery-mini-chart"
            points={Enum.map(@battery.points, &%{label: &1.label, value: &1.range_km})}
            unit="km"
            decimals={0}
            caption="Rated range on a full pack, month by month"
          />
          <p :if={@battery && @battery.degradation_percent} class="card__foot">
            <strong>{number(@battery.degradation_percent, 1)}%</strong>
            of rated range lost since {@battery.first && @battery.first.label}.
            <a class="link" href={~p"/battery"}>Full battery report →</a>
          </p>
        </section>
      </div>

      <div class="grid-2">
        <section class="card" aria-labelledby="live-title">
          <header class="card__head">
            <h2 class="card__title" id="live-title">Live vehicles</h2>
            <p class="card__sub">Simulated telemetry, refreshed every 4 seconds</p>
          </header>

          <.empty_state
            :if={@vitals == []}
            title="No live state yet"
            body="Add a vehicle and the simulator will start reporting its state."
          />

          <ul class="live-list">
            <li :for={row <- @vitals} class="live-list__item">
              <div class="live-list__head">
                <p class="live-list__name">{row.vehicle.name}</p>
                <.tag
                  tone={if row.charging_state == :charging, do: "accent", else: "neutral"}
                  label={Chargelog.Logbook.Vitals.state_label(row.charging_state)}
                  dot
                />
              </div>
              <div class="meter" role="presentation">
                <div class="meter__fill" style={"width: #{clamp_percent(row.soc_percent)}%"}></div>
              </div>
              <ul class="live-list__facts">
                <li><span>{number(row.soc_percent, 0)}%</span> charge</li>
                <li><span>{number(row.range_km, 0)} km</span> range</li>
                <li><span>{number(row.charger_power_kw, 1)} kW</span> power</li>
                <li><span>{number(row.outside_temp_c, 1)}°C</span> outside</li>
              </ul>
            </li>
          </ul>

          <p class="card__foot">
            <a class="link" href={~p"/vehicle"}>Open the live panel →</a>
          </p>
        </section>

        <section class="card" aria-labelledby="spend-title">
          <header class="card__head">
            <h2 class="card__title" id="spend-title">Charging spend</h2>
            <p class="card__sub">Euros per month, last 8 months</p>
          </header>
          <.bar_chart
            id="spend-chart"
            points={Enum.map(@spend, &%{label: &1.label, value: &1.cents / 100})}
            unit="EUR"
            decimals={0}
            caption="Charging cost per month in euros"
          />
        </section>
      </div>

      <div class="grid-2">
        <section class="card" aria-labelledby="recent-drives-title">
          <header class="card__head card__head--row">
            <div>
              <h2 class="card__title" id="recent-drives-title">Recent drives</h2>
              <p class="card__sub">Newest first</p>
            </div>
            <a class="link" href={~p"/drives"}>All drives →</a>
          </header>

          <.empty_state
            :if={@recent_drives == []}
            title="No drives logged yet"
            body="Log your first trip and the efficiency numbers start here."
            action_label="Log a drive"
            action_href={~p"/drives/new"}
          />

          <ul :if={@recent_drives != []} class="rows">
            <li :for={drive <- @recent_drives} class="row row--compact">
              <span class="row__glyph" aria-hidden="true">→</span>
              <div class="row__main">
                <a class="row__title" href={~p"/drives/#{drive.id}"}>
                  {drive.start_place} to {drive.end_place}
                </a>
                <p class="row__meta">
                  {datetime(drive.started_at)} · {drive.vehicle && drive.vehicle.name}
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
            </li>
          </ul>
        </section>

        <section class="card" aria-labelledby="recent-charging-title">
          <header class="card__head card__head--row">
            <div>
              <h2 class="card__title" id="recent-charging-title">Recent charging</h2>
              <p class="card__sub">Energy, cost and charger type</p>
            </div>
            <a class="link" href={~p"/charging"}>All sessions →</a>
          </header>

          <.empty_state
            :if={@recent_charging == []}
            title="No charging sessions yet"
            body="Log a session to see cost per kWh and charger mix."
            action_label="Add charging"
            action_href={~p"/charging/new"}
          />

          <ul :if={@recent_charging != []} class="rows">
            <li :for={session <- @recent_charging} class="row row--compact">
              <span class="row__glyph" aria-hidden="true">→</span>
              <div class="row__main">
                <a class="row__title" href={~p"/charging/#{session.id}"}>{session.location}</a>
                <p class="row__meta">
                  {datetime(session.started_at)} · {Chargelog.Logbook.ChargingSession.charger_label(
                    session.charger_type
                  )}
                </p>
              </div>
              <dl class="row__stats">
                <div>
                  <dt>Added</dt>
                  <dd>{number(session.kwh_added, 1)} kWh</dd>
                </div>
                <div>
                  <dt>Cost</dt>
                  <dd>{money(session.cost_cents)}</dd>
                </div>
                <div>
                  <dt>Price</dt>
                  <dd>{price_per_kwh(session.cost_cents, session.kwh_added)}</dd>
                </div>
              </dl>
            </li>
          </ul>
        </section>
      </div>

      <section class="card" aria-labelledby="garage-title">
        <header class="card__head">
          <h2 class="card__title" id="garage-title">Garage</h2>
          <p class="card__sub">Distance and efficiency per car</p>
        </header>
        <.empty_state
          :if={@by_vehicle == []}
          title="Your garage is empty"
          body="Vehicles are created with your account — seed data adds two demo cars."
        />
        <div class="garage">
          <article :for={entry <- @by_vehicle} class="garage__card">
            <p class="garage__name">{entry.vehicle.name}</p>
            <p class="garage__model">{entry.vehicle.model}</p>
            <dl class="garage__facts">
              <div>
                <dt>Drives</dt>
                <dd>{entry.drives}</dd>
              </div>
              <div>
                <dt>Distance</dt>
                <dd>{number(entry.distance_km, 0)} km</dd>
              </div>
              <div>
                <dt>Efficiency</dt>
                <dd>{number(entry.avg_wh_km, 1)} Wh/km</dd>
              </div>
              <div>
                <dt>Pack</dt>
                <dd>{number(entry.vehicle.battery_kwh, 0)} kWh</dd>
              </div>
            </dl>
          </article>
        </div>
      </section>
    </Layouts.app>
    """
  end

  defp clamp_percent(nil), do: 0

  defp clamp_percent(value) when is_number(value),
    do: value |> Kernel.*(1.0) |> Float.round(0) |> trunc() |> min(100) |> max(0)
end
