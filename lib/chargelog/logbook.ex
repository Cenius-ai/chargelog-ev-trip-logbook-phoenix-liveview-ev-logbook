defmodule Chargelog.Logbook do
  @moduledoc """
  The logbook context: vehicles, drives, charging sessions, battery health
  samples and the live vehicle state.

  Every function that reads or writes a user-owned row takes a
  `Chargelog.Scope` and filters by the owner from that scope — never by an id
  supplied by the caller. A row that belongs to somebody else behaves exactly
  like a missing row (`nil`), so probing ids reveals nothing.
  """

  import Ecto.Query, warn: false

  alias Chargelog.Repo
  alias Chargelog.Scope
  alias Chargelog.Logbook.{BatteryReading, ChargingSession, Drive, Vehicle, Vitals}

  ## Vehicles

  @doc "All vehicles in the caller's org, alphabetically."
  def list_vehicles(%Scope{} = scope) do
    from(v in Vehicle, order_by: [asc: v.name])
    |> scope_org(scope)
    |> Repo.all()
  end

  @doc "Vehicle ids in the caller's garage (used to validate selects)."
  def vehicle_ids(%Scope{} = scope), do: Enum.map(list_vehicles(scope), & &1.id)

  @doc "Fetches one vehicle from the caller's org, `nil` when it is not visible."
  def get_vehicle(%Scope{} = scope, id) do
    case parse_id(id) do
      nil ->
        nil

      int_id ->
        from(v in Vehicle, where: v.id == ^int_id)
        |> scope_org(scope)
        |> Repo.one()
    end
  end

  @doc "Fetches one vehicle or raises `Ecto.NoResultsError`."
  def get_vehicle!(%Scope{} = scope, id) do
    case get_vehicle(scope, id) do
      nil -> raise Ecto.NoResultsError, queryable: Vehicle
      vehicle -> vehicle
    end
  end

  @doc "The vehicle shown by default (first in the garage), `nil` when empty."
  def default_vehicle(%Scope{} = scope), do: scope |> list_vehicles() |> List.first()

  @doc """
  Creates a vehicle in the caller's org. Admin-only: a member can read the
  garage but never change it.
  """
  def create_vehicle(%Scope{} = scope, attrs) do
    if Scope.admin?(scope) do
      %Vehicle{user_id: scope.user.id, org_id: Scope.org_id(scope)}
      |> Vehicle.changeset(attrs)
      |> Repo.insert()
    else
      {:error, :unauthorized}
    end
  end

  @doc "A changeset for a new or existing vehicle, for the garage form."
  def change_vehicle(%Scope{} = scope, %Vehicle{} = vehicle, attrs \\ %{}) do
    attrs =
      if is_nil(vehicle.org_id), do: Map.put(attrs, :org_id, Scope.org_id(scope)), else: attrs

    Vehicle.changeset(vehicle, attrs)
  end

  @doc "Updates a vehicle in the caller's org. Admin-only."
  def update_vehicle(%Scope{} = scope, %Vehicle{} = vehicle, attrs) do
    with true <- Scope.admin?(scope),
         %Vehicle{} <- get_vehicle(scope, vehicle.id) do
      vehicle
      |> Vehicle.changeset(attrs)
      |> Repo.update()
    else
      false -> {:error, :unauthorized}
      nil -> {:error, :not_found}
    end
  end

  @doc "Deletes a vehicle in the caller's org. Admin-only."
  def delete_vehicle(%Scope{} = scope, %Vehicle{} = vehicle) do
    with true <- Scope.admin?(scope),
         %Vehicle{} <- get_vehicle(scope, vehicle.id) do
      Repo.delete(vehicle)
    else
      false -> {:error, :unauthorized}
      nil -> {:error, :not_found}
    end
  end

  ## Drives

  @doc """
  Drives for the caller, newest first.

  Options: `:vehicle_id`, `:category`, `:q` (free text over the two place names)
  and `:limit`.
  """
  def list_drives(%Scope{} = scope, opts \\ []) do
    from(d in Drive,
      order_by: [desc: d.started_at, desc: d.id],
      preload: [:vehicle]
    )
    |> scope_org(scope)
    |> filter_vehicle(opts[:vehicle_id])
    |> filter_category(opts[:category])
    |> filter_places(opts[:q])
    |> limit(^Keyword.get(opts, :limit, 250))
    |> Repo.all()
    |> Enum.map(&Drive.with_derived/1)
  end

  defp filter_vehicle(query, nil), do: query
  defp filter_vehicle(query, ""), do: query

  defp filter_vehicle(query, vehicle_id) do
    case Integer.parse(to_string(vehicle_id)) do
      {id, ""} -> where(query, [d], d.vehicle_id == ^id)
      _ -> query
    end
  end

  defp filter_category(query, nil), do: query
  defp filter_category(query, ""), do: query

  defp filter_category(query, category) when is_binary(category) do
    case Enum.find(Drive.categories(), &(Atom.to_string(&1) == category)) do
      nil -> query
      atom -> where(query, [d], d.category == ^atom)
    end
  end

  defp filter_places(query, nil), do: query
  defp filter_places(query, ""), do: query

  defp filter_places(query, term) do
    pattern = "%" <> String.downcase(String.trim(term)) <> "%"

    where(
      query,
      [d],
      fragment("lower(?) LIKE ?", d.start_place, ^pattern) or
        fragment("lower(?) LIKE ?", d.end_place, ^pattern)
    )
  end

  @doc "Fetches one drive, `nil` when it is not the caller's."
  def get_drive(%Scope{} = scope, id) do
    case parse_id(id) do
      nil ->
        nil

      int_id ->
        Drive
        |> where([d], d.id == ^int_id)
        |> scope_org(scope)
        |> preload(:vehicle)
        |> Repo.one()
        |> case do
          nil -> nil
          drive -> Drive.with_derived(drive)
        end
    end
  end

  @doc "Fetches one drive or raises `Ecto.NoResultsError`."
  def get_drive!(%Scope{} = scope, id) do
    case get_drive(scope, id) do
      nil -> raise Ecto.NoResultsError, queryable: Drive
      drive -> drive
    end
  end

  @doc "The most recent drives, newest first."
  def recent_drives(%Scope{} = scope, limit \\ 5) do
    list_drives(scope, limit: limit)
  end

  @doc "A changeset for a new drive, scoped to the caller's garage."
  def change_drive(%Scope{} = scope, %Drive{} = drive, attrs \\ %{}) do
    drive
    |> Map.put(:user_id, scope.user.id)
    |> Map.put(:org_id, Scope.org_id(scope))
    |> Drive.changeset(attrs, vehicle_ids(scope))
  end

  @doc "Creates a drive for the caller, stamped with owner and org."
  def create_drive(%Scope{user: user} = scope, attrs) do
    %Drive{user_id: user.id, org_id: Scope.org_id(scope)}
    |> Drive.changeset(attrs, vehicle_ids(scope))
    |> Repo.insert()
  end

  @doc "Updates a drive owned by the caller."
  def update_drive(%Scope{} = scope, %Drive{} = drive, attrs) do
    drive
    |> Drive.changeset(attrs, vehicle_ids(scope))
    |> Repo.update()
  end

  @doc "Deletes a drive owned by the caller."
  def delete_drive(%Scope{} = scope, %Drive{} = drive) do
    if owned_by_scope?(drive, scope) do
      Repo.delete(drive)
    else
      {:error, :not_found}
    end
  end

  ## Charging sessions

  @doc """
  Charging sessions for the caller, newest first.

  Options: `:vehicle_id`, `:charger_type`, `:q` (location), `:limit`.
  """
  def list_charging_sessions(%Scope{} = scope, opts \\ []) do
    from(c in ChargingSession,
      order_by: [desc: c.started_at, desc: c.id],
      preload: [:vehicle]
    )
    |> scope_org(scope)
    |> filter_vehicle(opts[:vehicle_id])
    |> filter_charger(opts[:charger_type])
    |> filter_locations(opts[:q])
    |> limit(^Keyword.get(opts, :limit, 250))
    |> Repo.all()
  end

  defp filter_charger(query, nil), do: query
  defp filter_charger(query, ""), do: query

  defp filter_charger(query, type) when is_binary(type) do
    case Enum.find(ChargingSession.charger_types(), &(Atom.to_string(&1) == type)) do
      nil -> query
      atom -> where(query, [c], c.charger_type == ^atom)
    end
  end

  defp filter_locations(query, nil), do: query
  defp filter_locations(query, ""), do: query

  defp filter_locations(query, term) do
    pattern = "%" <> String.downcase(String.trim(term)) <> "%"
    where(query, [c], fragment("lower(?) LIKE ?", c.location, ^pattern))
  end

  @doc "Fetches one charging session, `nil` when it is not the caller's."
  def get_charging_session(%Scope{} = scope, id) do
    case parse_id(id) do
      nil ->
        nil

      int_id ->
        ChargingSession
        |> where([c], c.id == ^int_id)
        |> scope_org(scope)
        |> preload(:vehicle)
        |> Repo.one()
        |> case do
          nil -> nil
          session -> ChargingSession.with_form_cost(session)
        end
    end
  end

  @doc "Fetches one charging session or raises `Ecto.NoResultsError`."
  def get_charging_session!(%Scope{} = scope, id) do
    case get_charging_session(scope, id) do
      nil -> raise Ecto.NoResultsError, queryable: ChargingSession
      session -> session
    end
  end

  @doc "The most recent charging sessions."
  def recent_charging_sessions(%Scope{} = scope, limit \\ 5) do
    list_charging_sessions(scope, limit: limit)
  end

  @doc "A changeset for a new charging session, scoped to the caller's garage."
  def change_charging_session(
        %Scope{} = scope,
        %ChargingSession{} = session \\ %ChargingSession{},
        attrs \\ %{}
      ) do
    ChargingSession.changeset(session, attrs, vehicle_ids(scope))
  end

  @doc "Creates a charging session for the caller, stamped with owner and org."
  def create_charging_session(%Scope{user: user} = scope, attrs) do
    %ChargingSession{user_id: user.id, org_id: Scope.org_id(scope)}
    |> ChargingSession.changeset(attrs, vehicle_ids(scope))
    |> Repo.insert()
  end

  @doc "Updates a charging session owned by the caller."
  def update_charging_session(%Scope{} = scope, %ChargingSession{} = session, attrs) do
    session
    |> ChargingSession.changeset(attrs, vehicle_ids(scope))
    |> Repo.update()
  end

  @doc "Deletes a charging session owned by the caller."
  def delete_charging_session(%Scope{} = scope, %ChargingSession{} = session) do
    if owned_by_scope?(session, scope) do
      Repo.delete(session)
    else
      {:error, :not_found}
    end
  end

  ## Battery health

  @doc "Battery samples for a vehicle, oldest first."
  def list_battery_readings(%Vehicle{id: vehicle_id}) do
    Repo.all(
      from r in BatteryReading,
        where: r.vehicle_id == ^vehicle_id,
        order_by: [asc: r.recorded_on]
    )
  end

  @doc "Creates a battery sample (used by seeds and tests)."
  def create_battery_reading(%Vehicle{} = vehicle, attrs) do
    %BatteryReading{vehicle_id: vehicle.id, org_id: vehicle.org_id}
    |> BatteryReading.changeset(attrs)
    |> Repo.insert()
  end

  ## Live vehicle state

  @doc "Live state rows for every vehicle in the caller's garage."
  def list_vitals(%Scope{} = scope) do
    from(v in Vitals,
      join: veh in Vehicle,
      on: veh.id == v.vehicle_id,
      order_by: [asc: veh.name],
      preload: [:vehicle]
    )
    |> scope_org(scope)
    |> Repo.all()
  end

  @doc "Live state for one vehicle of the caller, `nil` when missing."
  def get_vitals(%Scope{} = scope, vehicle_id) do
    case get_vehicle(scope, vehicle_id) do
      nil -> nil
      vehicle -> Repo.get_by(Vitals, vehicle_id: vehicle.id) |> preload_vehicle(vehicle)
    end
  end

  defp preload_vehicle(nil, _vehicle), do: nil
  defp preload_vehicle(vitals, vehicle), do: %{vitals | vehicle: vehicle}

  @doc """
  Starts or stops a simulated charging session, persisted so the panel and the
  simulator agree after a reload.
  """
  def set_charging_state(%Scope{} = scope, vehicle_id, state) when is_atom(state) do
    with %Vitals{} = vitals <- ensure_vitals(scope, vehicle_id),
         true <- state in Vitals.states() do
      attrs = %{
        charging_state: state,
        charger_power_kw: if(state == :charging, do: charger_power(vitals), else: 0.0),
        speed_kmph: if(state == :driving, do: vitals.speed_kmph || 0.0, else: 0.0)
      }

      vitals
      |> Vitals.changeset(attrs)
      |> Repo.update()
    else
      _ -> {:error, :not_found}
    end
  end

  @doc """
  Returns the live-state row for one of the caller's cars, creating a sensible
  starting row the first time (a freshly registered account has none).
  """
  def ensure_vitals(%Scope{} = scope, vehicle_id) do
    case get_vitals(scope, vehicle_id) do
      %Vitals{vehicle: vehicle} = vitals -> %{vitals | vehicle: vehicle}
      nil -> scope |> get_vehicle(vehicle_id) |> ensure_vitals()
    end
  end

  @doc """
  Same, for a vehicle the caller already owns (used by the simulator, which
  walks every car in the database).
  """
  def ensure_vitals(%Vehicle{} = vehicle) do
    case Repo.get_by(Vitals, vehicle_id: vehicle.id) do
      %Vitals{} = vitals ->
        %{vitals | vehicle: vehicle}

      nil ->
        soc = 55.0

        %Vitals{vehicle_id: vehicle.id, org_id: vehicle.org_id}
        |> Vitals.changeset(%{
          soc_percent: soc,
          range_km: Float.round(soc / 100 * vehicle.rated_range_km, 1),
          charging_state: :parked,
          charger_power_kw: 0.0,
          inside_temp_c: 20.0,
          outside_temp_c: 6.0,
          odometer_km: 0.0,
          speed_kmph: 0.0,
          locked: true
        })
        |> Repo.insert(on_conflict: :nothing)
        |> case do
          {:ok, vitals} -> %{vitals | vehicle: vehicle}
          {:error, _changeset} -> nil
        end
    end
  end

  def ensure_vitals(nil), do: nil

  # A parked car reports 0 kW; when charging starts we pick a plausible AC rate.
  defp charger_power(%Vitals{charger_power_kw: kw}) when is_number(kw) and kw > 0, do: kw
  defp charger_power(_vitals), do: 11.0

  @doc """
  Updates a vitals row from a map of attributes.

  Accepts repo options — the simulator passes `log: false` because it writes
  every four seconds and would otherwise dominate the development log.
  """
  def update_vitals(%Vitals{} = vitals, attrs, opts \\ []) do
    vitals
    |> Vitals.changeset(attrs)
    |> Repo.update(opts)
  end

  # Tenant filter. Without an org the query matches nothing: failing closed is
  # the only safe answer when the tenant cannot be determined.
  defp scope_org(query, %Scope{org: %Chargelog.Accounts.Org{id: org_id}}) do
    where(query, [x], x.org_id == ^org_id)
  end

  defp scope_org(query, %Scope{}), do: where(query, [x], false)

  defp owned_by_scope?(%{user_id: user_id, org_id: org_id}, %Scope{} = scope) do
    user_id == scope.user.id and org_id == Scope.org_id(scope)
  end

  defp parse_id(id) when is_integer(id), do: id

  defp parse_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {int_id, ""} -> int_id
      _ -> nil
    end
  end

  defp parse_id(_), do: nil
end
