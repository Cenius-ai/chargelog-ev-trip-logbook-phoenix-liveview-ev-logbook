defmodule Chargelog.Repo.Migrations.CreateBatteryReadings do
  use Ecto.Migration

  def change do
    create table(:battery_readings) do
      add :recorded_on, :date, null: false
      add :rated_range_km, :float, null: false
      add :capacity_kwh, :float, null: false
      add :odometer_km, :float
      add :vehicle_id, references(:vehicles, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:battery_readings, [:vehicle_id, :recorded_on],
             name: :battery_readings_vehicle_index
           )

    create unique_index(:battery_readings, [:vehicle_id, :recorded_on],
             name: :battery_readings_vehicle_month_index
           )
  end
end
