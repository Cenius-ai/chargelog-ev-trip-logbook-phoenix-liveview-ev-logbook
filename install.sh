#!/usr/bin/env bash
#
# Chargelog install — non-interactive, idempotent, exits when done.
#
# Installs the Elixir dependencies, compiles the app (including every HEEx
# template), creates the SQLite database, runs the migrations and seeds the
# demo garage. It never starts the web server: that is `mix phx.server`.
set -euo pipefail
cd "$(dirname "$0")"

export MIX_ENV="${MIX_ENV:-dev}"

echo "==> Chargelog install (MIX_ENV=$MIX_ENV)"

if ! command -v mix >/dev/null 2>&1; then
  echo "error: Elixir/Mix not found. Install Elixir 1.17 / OTP 27 first (see INSTALL.md)." >&2
  exit 1
fi

# Hex and rebar are interactive on a fresh machine; --force makes them silent.
mix local.hex --force
mix local.rebar --force

echo "==> Fetching dependencies"
mix deps.get

echo "==> Compiling (HEEx templates are compile-checked)"
mix compile

echo "==> Preparing the database"
mix ecto.create --quiet
mix ecto.migrate

echo "==> Seeding the demo garage (idempotent)"
mix run priv/repo/seeds.exs

echo
echo "==> Install complete."
echo "    Start the app:  mix phx.server"
echo "    Then open:      http://localhost:4000"
echo "    Demo login:     cenius@cenius.ai / cenius"
