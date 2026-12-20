defmodule ChargelogWeb.Charts do
  @moduledoc """
  Hand-rolled SVG charts with HTML axis labels.

  Two deliberate choices:

    * the plot is drawn with `preserveAspectRatio="none"` and every stroke uses
      `vector-effect="non-scaling-stroke"`, so the chart is fluid from 320px to
      1280px without distorting line weight;
    * the tick labels are HTML, not SVG text, so they stay at a readable size at
      every width instead of shrinking with the viewBox.

  Colours come from the hex chart tokens in the committed palette — chart
  libraries and canvas contexts cannot parse `oklch()` strings.
  """

  use Phoenix.Component

  @view_width 1000
  @view_height 320

  @doc """
  A line/area chart. `points` is a list of `%{label: String.t(), value: number | nil}`;
  nil values are skipped so a month without data shows a gap rather than a zero.
  """
  attr :id, :string, required: true
  attr :points, :list, required: true
  attr :unit, :string, default: ""
  attr :decimals, :integer, default: 0
  attr :caption, :string, required: true
  attr :variant, :string, default: "accent", values: ~w(accent ink)

  def line_chart(assigns) do
    values = present_values(assigns.points)
    {min, max} = bounds(values)
    plot = series(assigns.points, min, max)

    assigns =
      assign(assigns,
        values: values,
        min: min,
        max: max,
        plot: plot,
        empty: values == [],
        view_width: @view_width,
        view_height: @view_height,
        ticks: ticks(min, max, assigns.decimals),
        labels: labels(assigns.points)
      )

    ~H"""
    <figure class="chart" id={@id}>
      <p :if={@empty} class="chart__empty">No samples yet — the first reading will appear here.</p>
      <div :if={!@empty} class="chart__body">
        <div class="chart__ticks" aria-hidden="true">
          <span :for={tick <- @ticks}>{tick}</span>
        </div>
        <div class="chart__plot">
          <svg
            class={"chart__svg chart__svg--#{@variant}"}
            viewBox={"0 0 #{@view_width} #{@view_height}"}
            preserveAspectRatio="none"
            role="img"
            aria-label={@caption}
          >
            <line
              :for={y <- [0, @view_height / 2, @view_height]}
              x1="0"
              y1={y}
              x2={@view_width}
              y2={y}
              class="chart__grid"
              vector-effect="non-scaling-stroke"
            />
            <path d={@plot.area} class="chart__area" />
            <polyline
              points={@plot.line}
              class="chart__line"
              fill="none"
              vector-effect="non-scaling-stroke"
            />
          </svg>
        </div>
      </div>
      <figcaption class="chart__labels" aria-hidden="true">
        <span :for={label <- @labels}>{label}</span>
      </figcaption>
      <table class="visually-hidden">
        <caption>{@caption}</caption>
        <thead>
          <tr>
            <th scope="col">Period</th>
            <th scope="col">{@unit}</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={point <- @points}>
            <th scope="row">{point.label}</th>
            <td>
              {if is_number(point.value), do: round_value(point.value, @decimals), else: "no data"}
            </td>
          </tr>
        </tbody>
      </table>
    </figure>
    """
  end

  @doc """
  A bar chart for month-by-month comparisons. Bars baseline at zero.
  """
  attr :id, :string, required: true
  attr :points, :list, required: true
  attr :unit, :string, default: ""
  attr :decimals, :integer, default: 0
  attr :caption, :string, required: true

  def bar_chart(assigns) do
    values = present_values(assigns.points)
    max = Enum.max(values ++ [0])
    bars = bars(assigns.points, max)

    assigns =
      assign(assigns,
        values: values,
        max: max,
        bars: bars,
        empty: values == [],
        view_width: @view_width,
        view_height: @view_height,
        ticks: ticks(0, max, assigns.decimals),
        labels: labels(assigns.points)
      )

    ~H"""
    <figure class="chart" id={@id}>
      <p :if={@empty} class="chart__empty">Nothing recorded for this period yet.</p>
      <div :if={!@empty} class="chart__body">
        <div class="chart__ticks" aria-hidden="true">
          <span :for={tick <- @ticks}>{tick}</span>
        </div>
        <div class="chart__plot">
          <svg
            class="chart__svg"
            viewBox={"0 0 #{@view_width} #{@view_height}"}
            preserveAspectRatio="none"
            role="img"
            aria-label={@caption}
          >
            <line
              x1="0"
              y1={@view_height}
              x2={@view_width}
              y2={@view_height}
              class="chart__grid"
              vector-effect="non-scaling-stroke"
            />
            <rect
              :for={bar <- @bars}
              x={bar.x}
              y={bar.y}
              width={bar.width}
              height={bar.height}
              rx="2"
              class="chart__bar"
            />
          </svg>
        </div>
      </div>
      <figcaption class="chart__labels" aria-hidden="true">
        <span :for={label <- @labels}>{label}</span>
      </figcaption>
      <table class="visually-hidden">
        <caption>{@caption}</caption>
        <thead>
          <tr>
            <th scope="col">Period</th>
            <th scope="col">{@unit}</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={point <- @points}>
            <th scope="row">{point.label}</th>
            <td>
              {if is_number(point.value), do: round_value(point.value, @decimals), else: "no data"}
            </td>
          </tr>
        </tbody>
      </table>
    </figure>
    """
  end

  ## Geometry

  defp present_values(points) do
    points
    |> Enum.map(& &1.value)
    |> Enum.filter(&is_number/1)
  end

  defp bounds([]), do: {0, 1}

  defp bounds(values) do
    min = Enum.min(values)
    max = Enum.max(values)

    cond do
      # A flat series would divide by zero in the scale; give it a window.
      max - min < 0.0001 -> {min - max(1.0, abs(min) * 0.05), max + max(1.0, abs(max) * 0.05)}
      true -> pad(min, max)
    end
  end

  defp pad(min, max) do
    span = max - min
    {min - span * 0.12, max + span * 0.12}
  end

  defp series(points, min, max) do
    span = max - min
    count = max(length(points) - 1, 1)
    step = @view_width / count

    coords =
      points
      |> Enum.with_index()
      |> Enum.filter(fn {point, _index} -> is_number(point.value) end)
      |> Enum.map(fn {point, index} ->
        x = index * step
        y = @view_height - (point.value - min) / span * @view_height
        {Float.round(x, 2), Float.round(y, 2)}
      end)

    case coords do
      [] ->
        %{line: "", area: ""}

      [{x, y}] ->
        %{line: "#{x},#{y} #{x + 1},#{y}", area: ""}

      [{x0, y0} | _] = coords ->
        line = Enum.map_join(coords, " ", fn {x, y} -> "#{x},#{y}" end)
        {last_x, _} = List.last(coords)

        area =
          "M #{x0},#{@view_height} L #{x0},#{y0} " <>
            Enum.map_join(coords, " ", fn {x, y} -> "L #{x},#{y}" end) <>
            " L #{last_x},#{@view_height} Z"

        %{line: line, area: area}
    end
  end

  defp bars(points, max) do
    span = if max <= 0, do: 1, else: max
    count = max(length(points), 1)
    slot = @view_width / count
    width = slot * 0.56
    inset = (slot - width) / 2

    points
    |> Enum.with_index()
    |> Enum.map(fn {point, index} ->
      value = if is_number(point.value), do: max(point.value, 0), else: 0
      height = value / span * (@view_height - 8)
      x = index * slot + inset

      %{
        x: Float.round(x, 2),
        y: Float.round(@view_height - height, 2),
        width: Float.round(width, 2),
        height: Float.round(max(height, 0), 2)
      }
    end)
  end

  defp ticks(min, max, decimals) do
    mid = (min + max) / 2
    Enum.map([max, mid, min], &round_value(&1, decimals))
  end

  defp labels(points) do
    count = length(points)

    cond do
      count <= 8 -> Enum.map(points, & &1.label)
      true -> thin(points, count)
    end
  end

  # Keep at most six labels so they never collide at 320px.
  defp thin(points, count) do
    step = ceil(count / 6)

    Enum.with_index(points)
    |> Enum.map(fn {point, index} -> if rem(index, step) == 0, do: point.label, else: "" end)
  end

  defp round_value(value, decimals) when is_number(value) do
    value = value * 1.0

    if decimals == 0 do
      value |> Float.round(0) |> trunc() |> Integer.to_string()
    else
      :erlang.float_to_binary(Float.round(value, decimals), decimals: decimals)
    end
  end

  defp round_value(value, _decimals), do: to_string(value)
end
