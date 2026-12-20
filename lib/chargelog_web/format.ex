defmodule ChargelogWeb.Format do
  @moduledoc """
  Presentation helpers: numbers with thousands separators, round units, human
  dates and relative times.

  A missing value renders as an em dash rather than `nil`, `NaN` or an empty
  cell, and no raw ISO timestamp ever reaches the page.
  """

  @months ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)

  @doc "A number with thousands separators and fixed decimals."
  def number(value, decimals \\ 0)

  def number(nil, _decimals), do: "—"

  def number(value, decimals) when is_number(value) do
    rounded = Float.round(value * 1.0, decimals)
    [integer | fraction] = String.split(Float.to_string(rounded), ".")

    grouped =
      integer
      |> String.replace(~r/\B(?=(\d{3})+(?!\d))/, ",")

    case {decimals, fraction} do
      {0, _} ->
        grouped

      {count, [dec | _]} ->
        grouped <> "." <> String.pad_trailing(dec, count, "0")

      {count, []} ->
        grouped <> "." <> String.duplicate("0", count)
    end
  end

  def number(value, decimals), do: number(to_float(value), decimals)

  @doc "Currency amount from integer cents."
  def money(nil), do: "—"
  def money(cents) when is_integer(cents), do: "€" <> number(cents / 100, 2)

  @doc "Price per kWh from cents and energy."
  def price_per_kwh(nil, _kwh), do: "—"
  def price_per_kwh(_cents, nil), do: "—"

  def price_per_kwh(cents, kwh) when is_number(kwh) and kwh > 0 do
    "€" <> number(cents / 100 / kwh, 2)
  end

  def price_per_kwh(_cents, _kwh), do: "—"

  @doc "Minutes as `1 h 05 min` / `42 min`."
  def duration(nil), do: "—"

  def duration(minutes) when is_number(minutes) do
    minutes = trunc(minutes)
    hours = div(minutes, 60)
    rest = rem(minutes, 60)

    cond do
      hours == 0 -> "#{rest} min"
      rest == 0 -> "#{hours} h"
      true -> "#{hours} h #{String.pad_leading(Integer.to_string(rest), 2, "0")} min"
    end
  end

  @doc "`12 Mar 2025`."
  def date(nil), do: "—"

  def date(%DateTime{} = datetime) do
    "#{datetime.day} #{Enum.at(@months, datetime.month - 1)} #{datetime.year}"
  end

  def date(%Date{} = date), do: "#{date.day} #{Enum.at(@months, date.month - 1)} #{date.year}"

  @doc "`Tue 12 Mar · 14:32` — local-looking but always relative to the stored UTC."
  def datetime(nil), do: "—"

  def datetime(%DateTime{} = datetime) do
    "#{weekday(datetime)} #{datetime.day} #{Enum.at(@months, datetime.month - 1)} · " <>
      time(datetime)
  end

  @doc "`14:32`."
  def time(%DateTime{} = datetime) do
    String.pad_leading(Integer.to_string(datetime.hour), 2, "0") <>
      ":" <> String.pad_leading(Integer.to_string(datetime.minute), 2, "0")
  end

  def time(_), do: "—"

  @doc "`Mar 25` — short axis label."
  def month_year(year, month), do: "#{Enum.at(@months, month - 1)} #{rem(year, 100)}"

  @doc "`3 min ago` / `just now`, clamped so nothing says `-1 days ago`."
  def time_ago(nil), do: "—"

  def time_ago(%DateTime{} = datetime) do
    seconds = DateTime.diff(DateTime.utc_now(), datetime, :second)

    cond do
      seconds < 0 -> "just now"
      seconds < 10 -> "just now"
      seconds < 60 -> "#{seconds}s ago"
      seconds < 3_600 -> "#{div(seconds, 60)} min ago"
      seconds < 86_400 -> "#{div(seconds, 3_600)} h ago"
      seconds < 172_800 -> "yesterday"
      true -> "#{div(seconds, 86_400)} days ago"
    end
  end

  @doc "Value for a `datetime-local` input."
  def datetime_local(%DateTime{} = datetime) do
    Calendar.strftime(datetime, "%Y-%m-%dT%H:%M")
  end

  def datetime_local(_), do: ""

  defp weekday(%DateTime{year: y, month: m, day: d}) do
    case Date.day_of_week(Date.new!(y, m, d)) do
      1 -> "Mon"
      2 -> "Tue"
      3 -> "Wed"
      4 -> "Thu"
      5 -> "Fri"
      6 -> "Sat"
      7 -> "Sun"
    end
  end

  defp to_float(value) when is_integer(value), do: value * 1.0
  defp to_float(value) when is_binary(value), do: value |> Float.parse() |> elem(0)
  defp to_float(_value), do: 0.0
end
