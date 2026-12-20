defmodule Chargelog.Repo.Migrations.AddStateOfChargeToDrives do
  use Ecto.Migration

  def change do
    alter table(:drives) do
      add :soc_start, :integer
      add :soc_end, :integer
    end

    create constraint(:drives, :drives_soc_start_range,
             check: "soc_start IS NULL OR (soc_start >= 0 AND soc_start <= 100)"
           )

    create constraint(:drives, :drives_soc_end_range,
             check: "soc_end IS NULL OR (soc_end >= 0 AND soc_end <= 100)"
           )
  end
end
