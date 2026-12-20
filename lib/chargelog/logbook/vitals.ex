defmodule Chargelog.Logbook.Vitals do
  @moduledoc """
  The live vehicle state panel's data source.

  There is no car API in this project: a background simulator
  (`Chargelog.Telemetry.Simulator`) walks these values forward every few seconds
  and persists them, so the panel shows real stored state on every render and
  survives a restart.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @states [:parked, :charging, :driving, :complete]

  @type t :: %__MODULE__{}

  schema "vitals" do
    field :soc_percent, :float
    field :range_km, :float
    field :charging_state, Ecto.Enum, values: @states, default: :parked
    field :charger_power_kw, :float
    field :inside_temp_c, :float
    field :outside_temp_c, :float
    field :odometer_km, :float
    field :speed_kmph, :float
    field :locked, :boolean, default: true

    belongs_to :org, Chargelog.Accounts.Org
    belongs_to :vehicle, Chargelog.Logbook.Vehicle

    timestamps(type: :utc_datetime)
  end

  def states, do: @states

  def changeset(vitals, attrs) do
    vitals
    |> cast(attrs, [
      :vehicle_id,
      :soc_percent,
      :range_km,
      :charging_state,
      :charger_power_kw,
      :inside_temp_c,
      :outside_temp_c,
      :odometer_km,
      :speed_kmph,
      :locked
    ])
    |> validate_required([:vehicle_id, :soc_percent, :charging_state])
    |> validate_number(:soc_percent, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_inclusion(:charging_state, @states)
    |> unique_constraint(:vehicle_id)
  end

  @doc "Human label for a charging state."
  def state_label(:parked), do: "Parked"
  def state_label(:charging), do: "Charging"
  def state_label(:driving), do: "Driving"
  def state_label(:complete), do: "Charge complete"
  def state_label(_), do: "Unknown"
end
