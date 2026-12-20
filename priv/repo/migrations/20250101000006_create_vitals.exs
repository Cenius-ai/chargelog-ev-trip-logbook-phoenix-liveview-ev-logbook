defmodule Chargelog.Repo.Migrations.CreateVitals do
  use Ecto.Migration

  def change do
    create table(:vitals) do
      add :soc_percent, :float, null: false, default: 50.0
      add :range_km, :float, null: false, default: 0.0
      add :charging_state, :string, null: false, default: "parked"
      add :charger_power_kw, :float, null: false, default: 0.0
      add :inside_temp_c, :float
      add :outside_temp_c, :float
      add :odometer_km, :float
      add :speed_kmph, :float
      add :locked, :boolean, null: false, default: true
      add :vehicle_id, references(:vehicles, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:vitals, [:vehicle_id])
  end
end
