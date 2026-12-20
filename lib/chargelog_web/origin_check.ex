defmodule ChargelogWeb.OriginCheck do
  @moduledoc """
  WebSocket origin allowlist used by `check_origin` in every environment.

  The list is explicit and derived from configuration — never `false`:

    * the host(s) in `PHX_HOST` (comma separated, defaults to `localhost`)
    * `localhost` and any `*.localhost` name
    * loopback / private-network IP literals, so the app is reachable from a
      container, the local network or a local preview without opening the
      socket to arbitrary public sites
  """

  @loopback ~r/^127\.\d{1,3}\.\d{1,3}\.\d{1,3}$/
  @private_a ~r/^10\.\d{1,3}\.\d{1,3}\.\d{1,3}$/
  @private_b ~r/^192\.168\.\d{1,3}\.\d{1,3}$/
  @private_c ~r/^172\.(1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3}$/
  @link_local ~r/^169\.254\.\d{1,3}\.\d{1,3}$/

  @doc "Returns true when the websocket handshake originates from an allowed host."
  def allowed?(origin) when is_binary(origin) do
    case URI.parse(origin) do
      %URI{host: nil} -> false
      %URI{host: host} -> allowed_host?(host)
    end
  end

  def allowed?(_origin), do: false

  @doc "Returns true for a host name or IP literal the app trusts."
  def allowed_host?(host) when is_binary(host) do
    host = host |> String.downcase() |> trim_brackets()

    host in configured_hosts() or host == "localhost" or
      String.ends_with?(host, ".localhost") or private_or_loopback?(host)
  end

  def allowed_host?(_host), do: false

  defp configured_hosts do
    (System.get_env("PHX_HOST") || "localhost")
    |> String.split(",", trim: true)
    |> Enum.map(&(&1 |> String.trim() |> String.downcase() |> trim_brackets()))
  end

  defp trim_brackets(host), do: String.trim(host, "[]")

  # Loopback, RFC1918 private ranges, link-local and the wildcard addresses a
  # dev server may bind. A public host has to be listed in PHX_HOST.
  defp private_or_loopback?(host) do
    host in ["0.0.0.0", "::", "::1", ""] or
      Regex.match?(@loopback, host) or
      Regex.match?(@private_a, host) or
      Regex.match?(@private_b, host) or
      Regex.match?(@private_c, host) or
      Regex.match?(@link_local, host) or
      String.starts_with?(host, "fe80:") or
      String.starts_with?(host, "fd")
  end
end
