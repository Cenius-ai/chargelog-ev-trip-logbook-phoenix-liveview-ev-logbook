defmodule Chargelog.Logbook.Vehicle do
  @moduledoc """
  A car in the garage. Every vehicle belongs to exactly one account.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "vehicles" do
    field :name, :string
    field :model, :string
    field :trim, :string
    field :plate, :string
    field :battery_kwh, :float
    field :rated_range_km, :float

    belongs_to :org, Chargelog.Accounts.Org
    belongs_to :user, Chargelog.Accounts.User
    has_many :drives, Chargelog.Logbook.Drive
    has_many :charging_sessions, Chargelog.Logbook.ChargingSession
    has_many :battery_readings, Chargelog.Logbook.BatteryReading
    has_one :vitals, Chargelog.Logbook.Vitals

    timestamps(type: :utc_datetime)
  end

  def changeset(vehicle, attrs) do
    vehicle
    |> cast(attrs, [:name, :model, :trim, :plate, :battery_kwh, :rated_range_km])
    |> validate_required([:name, :model, :battery_kwh, :rated_range_km])
    |> validate_length(:name, max: 60)
    |> validate_number(:battery_kwh, greater_than: 0, less_than: 300)
    |> validate_number(:rated_range_km, greater_than: 0, less_than: 2000)
  end
end
