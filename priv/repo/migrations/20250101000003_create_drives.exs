defmodule Chargelog.Repo.Migrations.CreateDrives do
  use Ecto.Migration

  def change do
    create table(:drives) do
      add :started_at, :utc_datetime, null: false
      add :distance_km, :float, null: false
      add :duration_min, :integer, null: false
      add :energy_kwh, :float, null: false
      add :category, :string, null: false, default: "commute"
      add :start_place, :string, null: false
      add :end_place, :string, null: false
      add :outside_temp_c, :float
      add :notes, :text
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :vehicle_id, references(:vehicles, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    # Real database-level guards: Ecto validations only protect the paths that
    # go through the changeset, these protect the table itself (seeds, raw SQL,
    # future code).
    create constraint(:drives, :drives_distance_positive, check: "distance_km > 0")
    create constraint(:drives, :drives_duration_positive, check: "duration_min > 0")
    create constraint(:drives, :drives_energy_non_negative, check: "energy_kwh >= 0")

    create index(:drives, [:user_id, :started_at])
    create index(:drives, [:vehicle_id, :started_at])
  end
end
