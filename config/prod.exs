import Config

# Production keeps the default Phoenix security headers and does not force TLS:
# the delivered app is commonly run behind a reverse proxy on plain HTTP.
config :chargelog, ChargelogWeb.Endpoint, force_ssl: false

# Do not print debug messages in production
config :logger, level: :info

config :chargelog,
  prepare_database_on_boot: true,
  start_simulator: true

# Runtime production configuration, including reading
# of environment variables, is done on config/runtime.exs.
