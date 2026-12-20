defmodule ChargelogWeb.HealthController do
  @moduledoc "Cheap liveness probe."

  use ChargelogWeb, :controller

  def show(conn, _params) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, "ok")
  end
end
