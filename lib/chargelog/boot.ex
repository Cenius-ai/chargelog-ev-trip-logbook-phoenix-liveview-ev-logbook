defmodule Chargelog.Boot do
  @moduledoc """
  Boot-time database preparation — the reason a fresh clone works with a single
  command.

  The work is deliberately split so that the very first boot of an empty
  checkout is race-free:

    * `prepare_database/0` runs **before** the Repo pool starts (from
      `Chargelog.Application.start/2`) and opens the database with a single
      connection: create the file, run the pending migrations. Concurrent
      connections racing to switch a brand-new SQLite file into WAL mode is the
      classic "database is locked" on first boot, so it does not happen here at
      all.
    * the `Chargelog.Boot` process is a supervisor child started **after** the
      Repo, and only seeds: it needs a pool.

  Every step is idempotent and every failure is logged rather than fatal — a
  `mix ecto.*` task may be working on the same file, and refusing to boot is
  never the right answer.
  """

  use GenServer

  require Logger

  alias Chargelog.{Accounts, Repo, Seeds}

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    if enabled?() do
      safely("seeding", &seed_if_empty/0)
    end

    {:ok, %{}}
  end

  @doc """
  Creates the database file and runs the migrations on a single connection.

  Called before the Repo is supervised; safe to call repeatedly.
  """
  def prepare_database do
    if enabled?() do
      safely("creating the database", &ensure_storage/0)
      safely("migrating", &migrate/0)
    end

    :ok
  end

  defp enabled?, do: Application.get_env(:chargelog, :prepare_database_on_boot, false)

  defp safely(step, fun) do
    fun.()
  rescue
    error ->
      Logger.warning("boot: #{step} skipped: #{Exception.message(error)}")
  catch
    kind, reason ->
      Logger.warning("boot: #{step} skipped: #{inspect({kind, reason})}")
  end

  defp ensure_storage do
    config = Repo.config()

    case Repo.__adapter__().storage_up(config) do
      :ok ->
        Logger.info("boot: created database at #{config[:database]}")

      {:error, :already_up} ->
        :ok

      {:error, reason} ->
        Logger.warning("boot: could not create the database: #{inspect(reason)}")
    end
  end

  defp migrate do
    path = Application.app_dir(:chargelog, "priv/repo/migrations")

    {:ok, _migrated, _apps} =
      Ecto.Migrator.with_repo(Repo, fn repo -> Ecto.Migrator.run(repo, path, :up, all: true) end,
        pool_size: 1
      )
  end

  @doc "Seeds the demo garage when the database has no accounts yet."
  def seed_if_empty do
    if Application.get_env(:chargelog, :seed_on_boot, true) and Accounts.count_users() == 0 do
      Logger.info("boot: empty database, seeding the demo garage")
      Seeds.run()
    end
  end
end
