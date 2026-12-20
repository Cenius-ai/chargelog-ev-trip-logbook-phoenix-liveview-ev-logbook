defmodule ChargelogWeb.ChargeLive.Index do
  @moduledoc """
  Charging sessions: kWh added, cost, price per kWh and where the energy came
  from, plus the charger mix for the filtered set.
  """

  use ChargelogWeb, :live_view

  import ChargelogWeb.Format

  alias Chargelog.Logbook
  alias Chargelog.Logbook.ChargingSession

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope

    {:ok,
     socket
     |> assign(:page_title, "Charging")
     |> assign(:active, :charging)
     |> assign(:vehicles, Logbook.list_vehicles(scope))
     |> assign(:filters, %{"q" => "", "vehicle" => "", "charger_type" => ""})
     |> assign(:all_count, length(Logbook.list_charging_sessions(scope, limit: 1000)))
     |> load_sessions()}
  end

  @impl true
  def handle_event("filter", %{"filters" => params}, socket) do
    {:noreply,
     socket
     |> assign(:filters, Map.merge(socket.assigns.filters, params))
     |> load_sessions()}
  end

  def handle_event("clear_filters", _params, socket) do
    {:noreply,
     socket
     |> assign(:filters, %{"q" => "", "vehicle" => "", "charger_type" => ""})
     |> load_sessions()}
  end

  defp load_sessions(socket) do
    filters = socket.assigns.filters

    sessions =
      Logbook.list_charging_sessions(socket.assigns.current_scope,
        q: filters["q"],
        vehicle_id: filters["vehicle"],
        charger_type: filters["charger_type"]
      )

    kwh = Enum.reduce(sessions, 0.0, &(&1.kwh_added + &2))
    cents = Enum.reduce(sessions, 0, &(&1.cost_cents + &2))

    by_type =
      sessions
      |> Enum.group_by(& &1.charger_type)
      |> Enum.map(fn {type, rows} ->
        %{
          type: type,
          kwh: rows |> Enum.map(& &1.kwh_added) |> Enum.sum(),
          cents: rows |> Enum.map(& &1.cost_cents) |> Enum.sum(),
          count: length(rows)
        }
      end)
      |> Enum.sort_by(& &1.kwh, :desc)

    assign(socket,
      sessions: sessions,
      breakdown: by_type,
      totals: %{count: length(sessions), kwh: kwh, cents: cents, price: price_per_kwh(cents, kwh)}
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} active={@active}>
      <.page_head title="Charging" sub="Energy in, money out, charger by charger.">
        <:actions>
          <a class="btn btn--primary" href={~p"/charging/new"}>
            <.icon name="plus" size="16" /> Add charging
          </a>
        </:actions>
      </.page_head>

      <form class="filters" phx-change="filter" phx-submit="filter" id="charge-filters" role="search">
        <div class="field field--inline">
          <label class="field__label" for="charge-q">Search locations</label>
          <input
            class="input"
            type="search"
            id="charge-q"
            name="filters[q]"
            value={@filters["q"]}
            placeholder="e.g. Lier"
            autocomplete="off"
          />
        </div>

        <div class="field field--inline">
          <label class="field__label" for="charge-vehicle">Vehicle</label>
          <select class="input select" id="charge-vehicle" name="filters[vehicle]">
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
          <label class="field__label" for="charge-type">Charger</label>
          <select class="input select" id="charge-type" name="filters[charger_type]">
            <option value="">All chargers</option>
            <option
              :for={type <- ChargingSession.charger_types()}
              value={type}
              selected={@filters["charger_type"] == to_string(type)}
            >
              {ChargingSession.charger_label(type)}
            </option>
          </select>
        </div>

        <button type="button" class="btn btn--ghost btn--sm" phx-click="clear_filters">
          Clear filters
        </button>
      </form>

      <p class="result-line" role="status">
        <span><strong>{@totals.count}</strong> sessions</span>
        <span>{number(@totals.kwh, 1)} kWh</span>
        <span>{money(@totals.cents)}</span>
        <span>{@totals.price}/kWh average</span>
      </p>

      <.empty_state
        :if={@sessions == [] and @all_count == 0}
        title="No charging sessions yet"
        body="Log what went into the battery to see real cost per kWh."
        action_label="Add charging"
        action_href={~p"/charging/new"}
      />

      <.empty_state
        :if={@sessions == [] and @all_count > 0}
        title="No sessions match those filters"
        body="Try another location, car or charger type."
      >
        <button type="button" class="btn btn--primary" phx-click="clear_filters">
          Clear filters
        </button>
      </.empty_state>

      <div :if={@sessions != []} class="grid-2 grid-2--wide">
        <section class="card" aria-labelledby="charger-mix-title">
          <header class="card__head">
            <h2 class="card__title" id="charger-mix-title">Charger mix</h2>
            <p class="card__sub">Energy delivered per charger type</p>
          </header>
          <ul class="bars">
            <li :for={row <- @breakdown} class="bars__item">
              <div class="bars__head">
                <span class="bars__label">{ChargingSession.charger_label(row.type)}</span>
                <span class="bars__value">{number(row.kwh, 1)} kWh · {money(row.cents)}</span>
              </div>
              <div class="meter" role="presentation">
                <div
                  class="meter__fill meter__fill--soft"
                  style={"width: #{bar_width(row.kwh, @totals.kwh)}%"}
                >
                </div>
              </div>
              <p class="bars__meta">{row.count} sessions</p>
            </li>
          </ul>
        </section>

        <section class="card" aria-labelledby="session-list-title">
          <header class="card__head">
            <h2 class="card__title" id="session-list-title">Sessions</h2>
            <p class="card__sub">Newest first</p>
          </header>
          <ul class="rows rows--tight">
            <li :for={session <- @sessions} class="row row--compact">
              <span class="row__glyph" aria-hidden="true">→</span>
              <div class="row__main">
                <a class="row__title" href={~p"/charging/#{session.id}"}>{session.location}</a>
                <p class="row__meta">
                  {datetime(session.started_at)} · {ChargingSession.charger_label(
                    session.charger_type
                  )} · {session.vehicle && session.vehicle.name}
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
    </Layouts.app>
    """
  end

  defp bar_width(_value, total) when not is_number(total) or total <= 0, do: 0

  defp bar_width(value, total) do
    value |> Kernel./(total) |> Kernel.*(100) |> Float.round(1) |> max(2) |> min(100)
  end
end
