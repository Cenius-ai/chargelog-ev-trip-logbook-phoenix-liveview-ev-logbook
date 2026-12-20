defmodule Chargelog.Telemetry.Simulator do
  @moduledoc """
  A stand-in for a car API.

  Chargelog has no telemetry backend: this process walks each vehicle's stored
  state forward a plausible step every few seconds, writes it to the database
  and broadcasts the new state on `"vitals:<vehicle_id>"`.

  Two properties matter for the UI:

    * the tick is persisted, so the panel renders real state on a cold load and
      survives a restart;
    * the broadcast carries everything the panel needs, so a connected
      LiveView never queries the database per tick.
  """

  use GenServer
  require Logger

  import Ecto.Query, warn: false

  alias Chargelog.{Logbook, Repo}
  alias Chargelog.Logbook.Vehicle

  @interval :timer.seconds(4)

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "PubSub topic carrying one vehicle's live state."
  def topic(vehicle_id), do: "vitals:#{vehicle_id}"

  @impl true
  def init(_opts) do
    :rand.seed(:exsss, {20_261, 7, 11})
    schedule_tick()
    {:ok, %{ticks: 0}}
  end

  @impl true
  def handle_info(:tick, state) do
    advance_all()
    schedule_tick()
    {:noreply, %{state | ticks: state.ticks + 1}}
  end

  defp schedule_tick, do: Process.send_after(self(), :tick, @interval)

  # A tick that fails (for example while the schema is still being created on a
  # cold boot) must never take the simulator down with it.
  defp advance_all do
    # `log: false`: this runs every four seconds, and its queries would bury the
    # request log in development.
    Repo.all(from(v in Vehicle, preload: [:vitals]), log: false)
    |> Enum.each(&advance/1)
  rescue
    error ->
      Logger.debug("telemetry tick skipped: #{Exception.message(error)}")
  catch
    kind, reason ->
      Logger.debug("telemetry tick skipped: #{inspect({kind, reason})}")
  end

  # A car can exist without a state row (freshly registered accounts): create a
  # plausible one so the live panel has something to show.
  defp advance(%Vehicle{vitals: nil} = vehicle) do
    Logbook.ensure_vitals(vehicle)
    :ok
  end

  defp advance(%Vehicle{vitals: vitals, id: vehicle_id} = vehicle) do
    case Logbook.update_vitals(vitals, next_attributes(vitals, vehicle), log: false) do
      {:ok, updated} ->
        Phoenix.PubSub.broadcast(
          Chargelog.PubSub,
          topic(vehicle_id),
          {:vitals, payload(updated, vehicle)}
        )

      {:error, changeset} ->
        Logger.debug("telemetry update rejected: #{inspect(changeset.errors)}")
    end
  end

  defp next_attributes(vitals, vehicle) do
    rated_range = vehicle.rated_range_km || 500.0
    capacity = max(vehicle.battery_kwh || 75.0, 1.0)
    step_kwh = (vitals.charger_power_kw || 0.0) * (@interval / 3_600_000)

    case vitals.charging_state do
      :charging ->
        delta = step_kwh / capacity * 100
        soc = min(100.0, (vitals.soc_percent || 0.0) + delta)
        power = vitals.charger_power_kw || 11.0

        %{
          soc_percent: round1(soc),
          range_km: round1(soc / 100 * rated_range),
          charger_power_kw: round1(power),
          inside_temp_c: round1((vitals.inside_temp_c || 21.0) + 0.1),
          outside_temp_c: drift(vitals.outside_temp_c || 8.0, 0.2),
          speed_kmph: 0.0,
          charging_state: if(soc >= 99.9, do: :complete, else: :charging)
        }

      :complete ->
        %{
          soc_percent: 100.0,
          range_km: round1(rated_range),
          charger_power_kw: 0.0,
          outside_temp_c: drift(vitals.outside_temp_c || 8.0, 0.2),
          speed_kmph: 0.0
        }

      :driving ->
        soc = max(0.0, (vitals.soc_percent || 0.0) - 0.02)

        %{
          soc_percent: round1(soc),
          range_km: round1(soc / 100 * rated_range),
          speed_kmph: drift(vitals.speed_kmph || 0.0, 12.0),
          inside_temp_c: round1((vitals.inside_temp_c || 21.0) - 0.05),
          outside_temp_c: drift(vitals.outside_temp_c || 8.0, 0.2),
          charger_power_kw: 0.0
        }

      _parked ->
        %{
          soc_percent: round1(vitals.soc_percent || 0.0),
          range_km: round1((vitals.soc_percent || 0.0) / 100 * rated_range),
          speed_kmph: 0.0,
          charger_power_kw: 0.0,
          inside_temp_c: round1((vitals.inside_temp_c || 21.0) - 0.05),
          outside_temp_c: drift(vitals.outside_temp_c || 8.0, 0.2)
        }
    end
  end

  @doc "Full state map published to subscribers and rendered by the panel."
  def payload(vitals, vehicle) do
    %{
      vehicle_id: vehicle.id,
      vehicle_name: vehicle.name,
      model: vehicle.model,
      soc_percent: vitals.soc_percent,
      range_km: vitals.range_km,
      charging_state: vitals.charging_state,
      charger_power_kw: vitals.charger_power_kw,
      inside_temp_c: vitals.inside_temp_c,
      outside_temp_c: vitals.outside_temp_c,
      speed_kmph: vitals.speed_kmph,
      odometer_km: vitals.odometer_km,
      locked: vitals.locked,
      updated_at: DateTime.utc_now()
    }
  end

  defp drift(value, amplitude) do
    step = (:rand.uniform() - 0.5) * amplitude
    round1(value + step)
  end

  defp round1(value) when is_number(value), do: Float.round(value * 1.0, 1)
  defp round1(_), do: 0.0
end
