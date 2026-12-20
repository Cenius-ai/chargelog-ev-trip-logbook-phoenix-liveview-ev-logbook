defmodule Chargelog.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    # Migrations run on a single connection before the pool exists, so the very
    # first boot of an empty checkout cannot hit "database is locked".
    Chargelog.Boot.prepare_database()

    children =
      [
        ChargelogWeb.Telemetry,
        Chargelog.Repo,
        # Seeds (when the database is empty) before anything serves traffic.
        Chargelog.Boot,
        {Phoenix.PubSub, name: Chargelog.PubSub}
      ] ++
        simulator_children() ++
        [ChargelogWeb.Endpoint]

    opts = [strategy: :one_for_one, name: Chargelog.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  def config_change(changed, _new, removed) do
    ChargelogWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp simulator_children do
    if Application.get_env(:chargelog, :start_simulator, false) do
      [Chargelog.Telemetry.Simulator]
    else
      []
    end
  end
end
