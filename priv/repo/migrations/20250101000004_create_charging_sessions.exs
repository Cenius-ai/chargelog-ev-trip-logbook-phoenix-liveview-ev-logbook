defmodule Chargelog.Repo.Migrations.CreateChargingSessions do
  use Ecto.Migration

  def change do
    create table(:charging_sessions) do
      add :started_at, :utc_datetime, null: false
      add :ended_at, :utc_datetime
      add :kwh_added, :float, null: false
      add :cost_cents, :integer, null: false, default: 0
      add :charger_type, :string, null: false, default: "home"
      add :location, :string, null: false
      add :soc_start, :integer
      add :soc_end, :integer
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :vehicle_id, references(:vehicles, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create constraint(:charging_sessions, :charging_sessions_kwh_positive, check: "kwh_added > 0")

    create constraint(:charging_sessions, :charging_sessions_cost_non_negative,
             check: "cost_cents >= 0"
           )

    create index(:charging_sessions, [:user_id, :started_at])
    create index(:charging_sessions, [:vehicle_id, :started_at])
  end
end
