#!/usr/bin/env bash
#
# Start Chargelog in the foreground.
#
# Binds 0.0.0.0 and reads PORT (default 4000). Nothing is installed here — run
# ./install.sh first. Ctrl-C stops it.
set -euo pipefail
cd "$(dirname "$0")"

export MIX_ENV="${MIX_ENV:-dev}"
export PORT="${PORT:-4000}"

# A cold _build would compile inside the boot window; make sure it exists.
if [ ! -d "_build/$MIX_ENV" ]; then
  echo "==> No build found for $MIX_ENV, compiling first"
  mix local.hex --force
  mix local.rebar --force
  mix deps.get
  mix compile
fi

echo "==> Chargelog listening on http://0.0.0.0:${PORT}"
exec mix phx.server
