import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :chargelog, Chargelog.Repo,
  database: Path.expand("../chargelog_test.db", __DIR__),
  pool: Ecto.Adapters.SQL.Sandbox,
  journal_mode: :wal,
  busy_timeout: 5000,
  pool_size: 5

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :chargelog, ChargelogWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  # Same environment lookup as dev; the fallback is a marked development value.
  secret_key_base:
    System.get_env("SECRET_KEY_BASE") ||
      "cenius-dev-4f8b2d9c1a7e63508d2b4c6f9a1e3d7b5c8f0a2e4d6b8c1f3a5e7d9b0c2f4a68",
  server: false

# Tests control schema + data themselves: no boot-time migrations, no seeding,
# and no telemetry simulator writing to the sandboxed database.
config :chargelog,
  prepare_database_on_boot: false,
  seed_on_boot: false,
  start_simulator: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
