defmodule Chargelog.Repo.Migrations.CreateOrgs do
  use Ecto.Migration

  def change do
    create table(:orgs) do
      add :name, :string, null: false
      add :slug, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:orgs, [:slug])

    alter table(:users) do
      add :org_id, references(:orgs, on_delete: :delete_all)
    end

    create index(:users, [:org_id])

    # Existing accounts are moved into a personal org named after them, so the
    # column can be relied on immediately after this migration.
    execute("""
    INSERT INTO orgs (name, slug, inserted_at, updated_at)
    SELECT COALESCE(display_name, email), 'personal-' || id, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
    FROM users
    """)

    execute("""
    UPDATE users
    SET org_id = (SELECT o.id FROM orgs o WHERE o.slug = 'personal-' || users.id)
    WHERE org_id IS NULL
    """)
  end
end
