defmodule ChargelogWeb.VehicleLive do
  @moduledoc """
  The live vehicle panel — the product's defining screen.

  Composed as an editor/preview split: a monospaced telemetry stream on the left,
  the state panel it feeds on the right, and a collapsible console drawer beneath
  both.

  There is no car API in this project. `Chargelog.Telemetry.Simulator` advances
  each vehicle's stored state every four seconds, writes it to the database and
  broadcasts it; this LiveView subscribes and renders the broadcast payload (no
  per-tick queries) while the initial render reads the persisted row, so a cold
  load already shows real state.
  """

  use ChargelogWeb, :live_view

  import ChargelogWeb.Format

  alias Chargelog.Logbook
  alias Chargelog.Logbook.Vitals
  alias Chargelog.Telemetry.Simulator

  @max_events 14

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Live car")
     |> assign(:active, :vehicle)
     |> assign(:vehicles, Logbook.list_vehicles(socket.assigns.current_scope))
     |> assign(:vehicle, nil)
     |> assign(:state, nil)
     |> assign(:events, [])
     |> assign(:ticks, 0)
     |> assign(:subscribed_to, nil)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    vehicles = socket.assigns.vehicles

    vehicle =
      case params["vehicle"] do
        nil -> List.first(vehicles)
        id -> Logbook.get_vehicle(socket.assigns.current_scope, id) || List.first(vehicles)
      end

    socket = subscribe_to(socket, vehicle)

    state =
      vehicle && Logbook.get_vitals(socket.assigns.current_scope, vehicle.id)

    {:noreply,
     socket
     |> assign(:vehicle, vehicle)
     |> assign(:state, state)
     |> assign(:page_title, if(vehicle, do: "Live · #{vehicle.name}", else: "Live car"))}
  end

  @impl true
  def handle_info({:vitals, payload}, socket) do
    if socket.assigns.vehicle && payload.vehicle_id == socket.assigns.vehicle.id do
      {:noreply,
       socket
       |> assign(:state, Map.merge(socket.assigns.state || %Vitals{}, payload))
       |> assign(:ticks, socket.assigns.ticks + 1)
       |> update(:events, fn events ->
         [event_line(payload) | events] |> Enum.take(@max_events)
       end)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("start_charging", _params, socket) do
    set_state(socket, :charging, "Charging started.")
  end

  def handle_event("stop_charging", _params, socket) do
    set_state(socket, :parked, "Charging stopped.")
  end

  defp set_state(socket, state, message) do
    case Logbook.set_charging_state(
           socket.assigns.current_scope,
           socket.assigns.vehicle.id,
           state
         ) do
      {:ok, vitals} ->
        {:noreply,
         socket
         |> assign(:state, %{vitals | vehicle: socket.assigns.vehicle})
         |> put_flash(:info, message)}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "That vehicle is not available.")}
    end
  end

  defp subscribe_to(socket, nil), do: socket

  defp subscribe_to(socket, vehicle) do
    if connected?(socket) and socket.assigns.subscribed_to != vehicle.id do
      if socket.assigns.subscribed_to,
        do:
          Phoenix.PubSub.unsubscribe(
            Chargelog.PubSub,
            Simulator.topic(socket.assigns.subscribed_to)
          )

      Phoenix.PubSub.subscribe(Chargelog.PubSub, Simulator.topic(vehicle.id))
    end

    assign(socket, :subscribed_to, vehicle.id)
  end

  defp event_line(payload) do
    %{
      at: payload.updated_at,
      soc: number(payload.soc_percent, 1),
      state: Vitals.state_label(payload.charging_state),
      power: number(payload.charger_power_kw, 1),
      range: number(payload.range_km, 0),
      temp: number(payload.outside_temp_c, 1)
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} active={@active}>
      <.page_head
        title="Live car"
        sub="Simulated telemetry, persisted every four seconds and pushed over LiveView."
      />

      <.empty_state
        :if={@vehicles == []}
        title="No vehicle to watch"
        body="The live panel appears once a vehicle exists in your garage."
      />

      <div :if={@vehicles != []}>
        <nav class="tabs" aria-label="Vehicle">
          <.link
            :for={vehicle <- @vehicles}
            patch={~p"/vehicle?vehicle=#{vehicle.id}"}
            class={"tabs__tab #{if vehicle.id == @vehicle.id, do: "tabs__tab--active"}"}
            aria-current={if vehicle.id == @vehicle.id, do: "page", else: nil}
          >
            {vehicle.name}
          </.link>
        </nav>

        <div class="split">
          <section class="split__pane card card--console" aria-labelledby="stream-title">
            <header class="card__head card__head--row">
              <div>
                <h2 class="card__title" id="stream-title">Telemetry stream</h2>
                <p class="card__sub">Incoming frames, newest first</p>
              </div>
              <.tag
                tone={if @state && @state.charging_state == :charging, do: "accent", else: "neutral"}
                label={if @state, do: Vitals.state_label(@state.charging_state), else: "waiting"}
                dot
              />
            </header>

            <div
              class="console"
              id="telemetry-console"
              phx-hook="Stream"
              role="log"
              aria-live="polite"
            >
              <p :if={@events == []} class="console__line console__line--muted">
                # waiting for the next frame… showing the persisted state instead
              </p>
              <p :for={event <- @events} class="console__line">
                <span class="console__time">{time(event.at)}</span>
                <span class="console__key">soc</span>={event.soc}%&nbsp; <span class="console__key">range</span>={event.range}km&nbsp; <span class="console__key">power</span>={event.power}kW&nbsp; <span class="console__key">state</span>={event.state}&nbsp; <span class="console__key">out</span>={event.temp}°C
              </p>
            </div>

            <p class="card__foot console__foot">
              {if @state, do: "Last frame " <> time_ago(@state.updated_at), else: "No frames yet"} · {@ticks} frames received on this page
            </p>
          </section>

          <section class="split__pane card" aria-labelledby="state-title">
            <header class="card__head">
              <h2 class="card__title" id="state-title">Vehicle state</h2>
              <p class="card__sub">{@vehicle.name} · {@vehicle.model}</p>
            </header>

            <p :if={@state == nil} class="muted">
              This vehicle has no live state row yet. Start charging to create one.
            </p>

            <div :if={@state} class="panel">
              <div class="panel__soc">
                <p class="panel__soc-value">
                  <span class="panel__number">{number(@state.soc_percent, 0)}</span><span class="panel__unit">%</span>
                </p>
                <div class="meter meter--tall" role="presentation">
                  <div class="meter__fill" style={"width: #{percent(@state.soc_percent)}%"}></div>
                </div>
                <p class="panel__soc-meta">{number(@state.range_km, 0)} km estimated range</p>
              </div>

              <dl class="panel__grid">
                <div>
                  <dt>Charging state</dt>
                  <dd>{Vitals.state_label(@state.charging_state)}</dd>
                </div>
                <div>
                  <dt>Charger power</dt>
                  <dd>{number(@state.charger_power_kw, 1)} kW</dd>
                </div>
                <div>
                  <dt>Inside</dt>
                  <dd>{number(@state.inside_temp_c, 1)} °C</dd>
                </div>
                <div>
                  <dt>Outside</dt>
                  <dd>{number(@state.outside_temp_c, 1)} °C</dd>
                </div>
                <div>
                  <dt>Odometer</dt>
                  <dd>{number(@state.odometer_km, 0)} km</dd>
                </div>
                <div>
                  <dt>Locked</dt>
                  <dd>{if @state.locked, do: "Yes", else: "No"}</dd>
                </div>
              </dl>

              <div class="panel__actions">
                <button
                  :if={@state.charging_state != :charging}
                  type="button"
                  class="btn btn--primary"
                  phx-click="start_charging"
                  phx-disable-with="Starting…"
                >
                  <.icon name="bolt" size="16" /> Start charging
                </button>
                <button
                  :if={@state.charging_state == :charging}
                  type="button"
                  class="btn btn--ghost"
                  phx-click="stop_charging"
                  phx-disable-with="Stopping…"
                >
                  Stop charging
                </button>
                <p class="panel__note">
                  The change is written to the database, so the simulator and this panel
                  agree again after a reload.
                </p>
              </div>
            </div>
          </section>
        </div>

        <details class="drawer">
          <summary class="drawer__summary">
            <span class="drawer__title">Simulation console</span>
            <span class="drawer__meta">4 s cadence · {length(@vehicles)} vehicles</span>
          </summary>
          <div class="drawer__body">
            <dl class="facts facts--tight">
              <div>
                <dt>Source</dt>
                <dd>In-process simulator — no car API, no network</dd>
              </div>
              <div>
                <dt>Interval</dt>
                <dd>Every 4 seconds, per running server</dd>
              </div>
              <div>
                <dt>Persistence</dt>
                <dd>Each frame is written to the vitals row before it is broadcast</dd>
              </div>
              <div>
                <dt>Transport</dt>
                <dd>Phoenix PubSub topic <code>vitals:{@vehicle.id}</code></dd>
              </div>
              <div>
                <dt>Subscribers</dt>
                <dd>This page ({@ticks} frames on this connection)</dd>
              </div>
            </dl>
          </div>
        </details>
      </div>
    </Layouts.app>
    """
  end

  defp percent(nil), do: 0

  defp percent(value) when is_number(value) do
    value |> Kernel.*(1.0) |> Float.round(0) |> trunc() |> min(100) |> max(0)
  end
end
