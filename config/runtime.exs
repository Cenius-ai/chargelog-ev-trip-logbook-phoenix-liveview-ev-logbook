import Config

# config/runtime.exs is executed for all environments, including during releases.
# It runs after compilation and before the system starts, so it is the right
# place to read environment variables.

if System.get_env("PHX_SERVER") do
  config :chargelog, ChargelogWeb.Endpoint, server: true
end

config :chargelog, ChargelogWeb.Endpoint,
  http: [
    ip: {0, 0, 0, 0},
    port: String.to_integer(System.get_env("PORT", "4000"))
  ]

if config_env() == :prod do
  # Embedded SQLite by default: a relative file inside the project, created on
  # boot. Point DATABASE_PATH elsewhere if you prefer.
  database_path = System.get_env("DATABASE_PATH", "./chargelog.db")

  config :chargelog, Chargelog.Repo,
    database: database_path,
    pool_size: String.to_integer(System.get_env("POOL_SIZE", "5"))

  # Production requires a real signing key and fails fast without one.
  # `install.sh` generates it into .env (loaded by `start.sh`); development and
  # test have their own clearly-marked dev fallback in dev.exs / test.exs.
  secret_key_base = System.fetch_env!("SECRET_KEY_BASE")

  host = System.get_env("PHX_HOST", "localhost")
  port = String.to_integer(System.get_env("PORT", "4000"))

  config :chargelog, ChargelogWeb.Endpoint,
    url: [host: host, port: port, scheme: System.get_env("PHX_SCHEME", "http")],
    secret_key_base: secret_key_base,
    check_origin: {ChargelogWeb.OriginCheck, :allowed?, []}
end
