defmodule Chargelog.Logbook.BatteryReading do
  @moduledoc """
  A monthly (or per-charge) battery health sample: the range the car reports on
  a full pack, plus the usable capacity and odometer at that moment.

  The degradation chart is drawn from these rows, grouped by month in Elixir so
  the grouping is explicit and timezone-free.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "battery_readings" do
    field :recorded_on, :date
    field :rated_range_km, :float
    field :capacity_kwh, :float
    field :odometer_km, :float

    belongs_to :org, Chargelog.Accounts.Org
    belongs_to :vehicle, Chargelog.Logbook.Vehicle

    timestamps(type: :utc_datetime)
  end

  def changeset(reading, attrs) do
    reading
    |> cast(attrs, [:vehicle_id, :recorded_on, :rated_range_km, :capacity_kwh, :odometer_km])
    |> validate_required([:vehicle_id, :recorded_on, :rated_range_km, :capacity_kwh])
    |> validate_number(:rated_range_km, greater_than: 0, less_than: 2000)
    |> validate_number(:capacity_kwh, greater_than: 0, less_than: 300)
    |> unique_constraint([:vehicle_id, :recorded_on])
  end
end
