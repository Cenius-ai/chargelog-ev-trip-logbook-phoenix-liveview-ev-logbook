defmodule Chargelog.Repo.Migrations.AddOrgToLogbook do
  use Ecto.Migration

  @tables [:vehicles, :drives, :charging_sessions, :battery_readings, :vitals]

  def change do
    for table <- @tables do
      alter table(table) do
        add :org_id, references(:orgs, on_delete: :delete_all)
      end

      create index(table, [:org_id])
    end

    # Backfill from the owning account (battery readings and vitals inherit the
    # org of the vehicle they belong to).
    for table <- [:vehicles, :drives, :charging_sessions] do
      execute("""
      UPDATE #{table}
      SET org_id = (SELECT u.org_id FROM users u WHERE u.id = #{table}.user_id)
      WHERE org_id IS NULL
      """)
    end

    for table <- [:battery_readings, :vitals] do
      execute("""
      UPDATE #{table}
      SET org_id = (SELECT v.org_id FROM vehicles v WHERE v.id = #{table}.vehicle_id)
      WHERE org_id IS NULL
      """)
    end
  end
end
