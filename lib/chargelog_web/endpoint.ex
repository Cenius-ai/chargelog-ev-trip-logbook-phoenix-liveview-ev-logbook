defmodule ChargelogWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :chargelog

  # The session is stored in a signed, HttpOnly cookie. `same_site: "Lax"` blocks
  # cross-site POSTs while keeping normal navigation working over plain HTTP
  # (a `secure: true` cookie would be dropped by the local preview).
  @session_options [
    store: :cookie,
    key: "_chargelog_key",
    signing_salt: "vFaD4HUw",
    same_site: "Lax",
    http_only: true,
    max_age: 60 * 60 * 24 * 14
  ]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: @session_options]],
    longpoll: [connect_info: [session: @session_options]]

  # Serve at "/" the static files from "priv/static".
  plug Plug.Static,
    at: "/",
    from: :chargelog,
    gzip: not code_reloading?,
    only: ChargelogWeb.static_paths(),
    raise_on_missing_only: code_reloading?

  # The Phoenix socket client and the LiveView client both ship inside their
  # Hex dependencies; serve them from there instead of vendoring a copy or
  # downloading anything at runtime.
  plug Plug.Static,
    at: "/vendor/phoenix",
    from: {:phoenix, "priv/static"},
    only: ["phoenix.mjs"],
    gzip: false

  plug Plug.Static,
    at: "/vendor/phoenix_live_view",
    from: {:phoenix_live_view, "priv/static"},
    only: ["phoenix_live_view.esm.js"],
    gzip: false

  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader
  end

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug ChargelogWeb.Router
end
