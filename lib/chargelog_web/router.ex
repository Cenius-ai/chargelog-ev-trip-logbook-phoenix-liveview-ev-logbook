defmodule ChargelogWeb.Router do
  use ChargelogWeb, :router

  import ChargelogWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ChargelogWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_user
  end

  # Public pages. A signed-in visitor is bounced to the dashboard.
  scope "/", ChargelogWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    get "/login", SessionController, :new
    get "/register", RegistrationController, :new
  end

  scope "/", ChargelogWeb do
    pipe_through :browser

    post "/login", SessionController, :create
    post "/register", RegistrationController, :create
    delete "/logout", SessionController, :delete
    # Deploy health check. /health is kept as a short alias.
    get "/healthz", HealthController, :show
    get "/health", HealthController, :show
  end

  # Everything else belongs to a signed-in user. The plug covers the initial
  # HTTP request (the dead render), the on_mount hook covers the socket.
  scope "/", ChargelogWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :authenticated, on_mount: [{ChargelogWeb.UserAuth, :ensure_authenticated}] do
      live "/", DashboardLive, :index

      live "/drives", DriveLive.Index, :index
      live "/drives/new", DriveLive.Form, :new
      live "/drives/:id/edit", DriveLive.Form, :edit
      live "/drives/:id", DriveLive.Show, :show

      live "/charging", ChargeLive.Index, :index
      live "/charging/new", ChargeLive.Form, :new
      live "/charging/:id/edit", ChargeLive.Form, :edit
      live "/charging/:id", ChargeLive.Show, :show

      live "/battery", BatteryLive, :index
      live "/vehicle", VehicleLive, :index
    end
  end
end
