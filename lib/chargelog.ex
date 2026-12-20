defmodule Chargelog do
  @moduledoc """
  Chargelog is a self-hosted EV logbook: drives, charging sessions, battery
  health and a simulated live vehicle state.

  The domain lives in four contexts:

    * `Chargelog.Accounts` — registration and credential checks
    * `Chargelog.Logbook` — vehicles, drives, charging sessions, battery samples
      and live state, all scoped to an owner
    * `Chargelog.Stats` — the aggregates behind the dashboard and the charts
    * `Chargelog.Telemetry.Simulator` — the in-process stand-in for a car API
  """
end
