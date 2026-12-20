defmodule Chargelog.Repo.Migrations.CreateVehicles do
  use Ecto.Migration

  def change do
    create table(:vehicles) do
      add :name, :string, null: false
      add :model, :string, null: false
      add :trim, :string
      add :plate, :string
      add :battery_kwh, :float, null: false
      add :rated_range_km, :float, null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:vehicles, [:user_id])
    create unique_index(:vehicles, [:user_id, :name])
  end
end
