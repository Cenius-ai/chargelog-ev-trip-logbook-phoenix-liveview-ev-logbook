import Config

# Configure your database. A relative SQLite file next to the project keeps the
# app self-contained: `mix ecto.setup` (or a plain boot) creates and seeds it.
config :chargelog, Chargelog.Repo,
  database: Path.expand("../chargelog_dev.db", __DIR__),
  pool_size: 5,
  # WAL + a generous busy timeout: the simulator, the seeder and the web
  # requests all write to the same file.
  journal_mode: :wal,
  busy_timeout: 5000,
  # Log SQL at :info and above — the simulator writes every four seconds and
  # full debug logging drowns the request log.
  log: :info,
  stacktrace: true,
  show_sensitive_data_on_connection_error: true

# For development, we disable any cache and enable
# debugging and code reloading.
config :chargelog, ChargelogWeb.Endpoint,
  # Bind to 0.0.0.0 so the app is reachable from any interface (containers, the
  # local network, an automated preview). Override the port with PORT.
  http: [
    ip: {0, 0, 0, 0},
    port: String.to_integer(System.get_env("PORT", "4000"))
  ],
  # Explicit origin allowlist derived from PHX_HOST plus localhost/loopback —
  # never `false`.
  check_origin: {ChargelogWeb.OriginCheck, :allowed?, []},
  code_reloader: true,
  debug_errors: true,
  # Cookie/session signing key. Read from the environment; the fallback below is a
  # clearly-marked development value (never a production secret) so a fresh
  # clone boots with no .env at all.
  secret_key_base:
    System.get_env("SECRET_KEY_BASE") ||
      "cenius-dev-4f8b2d9c1a7e63508d2b4c6f9a1e3d7b5c8f0a2e4d6b8c1f3a5e7d9b0c2f4a68",
  watchers: []

# Reload browser tabs when matching files change.
config :chargelog, ChargelogWeb.Endpoint,
  live_reload: [
    web_console_logger: true,
    patterns: [
      # Static assets, except user uploads
      ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg|woff2)$",
      # Router, Controllers, LiveViews and LiveComponents
      ~r"lib/chargelog_web/router\.ex$",
      ~r"lib/chargelog_web/(controllers|live|components)/.*\.(ex|heex)$"
    ]
  ]

# Enable dev routes for the mailbox and friends.
config :chargelog, dev_routes: true

# Run migrations and seed an empty database on boot so a fresh clone works with
# a single command (`mix phx.server`) and no manual setup step.
config :chargelog,
  prepare_database_on_boot: true,
  start_simulator: true

# Do not include metadata nor timestamps in development logs
config :logger, :default_formatter, format: "[$level] $message\n"

# Set a higher stacktrace during development. Avoid configuring such
# in production as building large stacktraces may be expensive.
config :phoenix, :stacktrace_depth, 20

# Initialize plugs at runtime for faster development compilation
config :phoenix, :plug_init_mode, :runtime

config :phoenix_live_view,
  # Keep debug annotations out of the served markup: the HTML is what users and
  # crawlers see, and comments between text nodes make the page read badly.
  debug_heex_annotations: false,
  debug_attributes: false,
  enable_expensive_runtime_checks: true
