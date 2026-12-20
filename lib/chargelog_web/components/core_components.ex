defmodule ChargelogWeb.CoreComponents do
  @moduledoc """
  The small set of UI primitives every screen reuses: form fields, buttons,
  status tags, empty states, stat tiles and flash messages.

  Everything is plain HEEx — no HTML is ever built as a string — so user input
  (place names, notes, display names) is escaped by the template engine.
  """

  use Phoenix.Component

  @doc """
  Renders flash messages. Errors are assertive, notices polite.
  """
  attr :flash, :map, required: true
  attr :id, :string, default: "flash-group"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} class="flash-group" aria-live="polite">
      <div :for={{kind, message} <- @flash} class={"flash flash--#{kind}"} role="status">
        <span class="flash__glyph" aria-hidden="true">◆</span>
        <span class="flash__text">{message}</span>
      </div>
    </div>
    """
  end

  @doc """
  A labelled input. Renders the message for the field underneath it and marks
  the control `aria-invalid` so assistive tech reports it too.
  """
  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :type, :string, default: "text"
  attr :hint, :string, default: nil

  attr :rest, :global,
    include: ~w(step min max maxlength pattern placeholder autocomplete inputmode required)

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    assigns =
      assigns
      |> assign(:field_id, field.id)
      |> assign(:field_name, field.name)
      |> assign(:field_value, Phoenix.HTML.Form.normalize_value(assigns.type, field.value))
      |> assign(:errors, Enum.map(field.errors, &translate_error/1))
      |> assign(:describedby, describedby(field, assigns[:hint]))

    ~H"""
    <div class={["field", @errors != [] && "field--invalid"]}>
      <label class="field__label" for={@field_id}>{@label}</label>
      <input
        type={@type}
        class="input"
        id={@field_id}
        name={@field_name}
        value={@field_value}
        aria-invalid={@errors != []}
        aria-describedby={@describedby}
        {@rest}
      />
      <p :if={@hint && @errors == []} class="field__hint" id={"#{@field_id}-hint"}>{@hint}</p>
      <p :for={msg <- @errors} class="field__error" id={"#{@field_id}-error"} data-role="field-error">
        {msg}
      </p>
    </div>
    """
  end

  @doc "A labelled `<select>` with real options."
  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :options, :list, required: true, doc: "[{label, value}]"
  attr :hint, :string, default: nil
  attr :prompt, :string, default: nil
  attr :rest, :global, include: ~w(required)

  def select(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    assigns =
      assigns
      |> assign(:field_id, field.id)
      |> assign(:field_name, field.name)
      |> assign(:field_value, field.value)
      |> assign(:errors, Enum.map(field.errors, &translate_error/1))
      |> assign(:describedby, describedby(field, assigns[:hint]))

    ~H"""
    <div class={["field", @errors != [] && "field--invalid"]}>
      <label class="field__label" for={@field_id}>{@label}</label>
      <select
        class="input select"
        id={@field_id}
        name={@field_name}
        aria-invalid={@errors != []}
        aria-describedby={@describedby}
        {@rest}
      >
        <option :if={@prompt} value="">{@prompt}</option>
        {Phoenix.HTML.Form.options_for_select(@options, @field_value)}
      </select>
      <p :if={@hint && @errors == []} class="field__hint" id={"#{@field_id}-hint"}>{@hint}</p>
      <p :for={msg <- @errors} class="field__error" id={"#{@field_id}-error"} data-role="field-error">
        {msg}
      </p>
    </div>
    """
  end

  @doc "A labelled textarea."
  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :hint, :string, default: nil
  attr :rest, :global, include: ~w(rows maxlength placeholder required)

  def textarea(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    assigns =
      assigns
      |> assign(:field_id, field.id)
      |> assign(:field_name, field.name)
      |> assign(:field_value, field.value)
      |> assign(:errors, Enum.map(field.errors, &translate_error/1))
      |> assign(:describedby, describedby(field, assigns[:hint]))

    ~H"""
    <div class={["field", @errors != [] && "field--invalid"]}>
      <label class="field__label" for={@field_id}>{@label}</label>
      <textarea
        class="input textarea"
        id={@field_id}
        name={@field_name}
        aria-invalid={@errors != []}
        aria-describedby={@describedby}
        {@rest}
      >{@field_value}</textarea>
      <p :if={@hint && @errors == []} class="field__hint" id={"#{@field_id}-hint"}>{@hint}</p>
      <p :for={msg <- @errors} class="field__error" id={"#{@field_id}-error"} data-role="field-error">
        {msg}
      </p>
    </div>
    """
  end

  defp describedby(field, hint) do
    (field.errors != [] && "#{field.id}-error") || (hint && "#{field.id}-hint") || nil
  end

  @doc "A status tag: colour plus a word, never colour alone."
  attr :tone, :string, default: "neutral", values: ~w(neutral accent good warn danger)
  attr :label, :string, required: true
  attr :dot, :boolean, default: false

  def tag(assigns) do
    ~H"""
    <span class={"tag tag--#{@tone}"}>
      <span :if={@dot} class="tag__dot" aria-hidden="true"></span>{@label}
    </span>
    """
  end

  @doc """
  The empty state for a data region: what is missing, why, and the one action
  that fixes it.
  """
  attr :title, :string, required: true
  attr :body, :string, default: nil
  attr :action_label, :string, default: nil
  attr :action_href, :string, default: nil
  attr :on_action, :string, default: nil
  slot :inner_block

  def empty_state(assigns) do
    ~H"""
    <div class="empty">
      <p class="empty__glyph" aria-hidden="true">→</p>
      <p class="empty__title">{@title}</p>
      <p :if={@body} class="empty__body">{@body}</p>
      {render_slot(@inner_block)}
      <a :if={@action_href} class="btn btn--primary" href={@action_href}>{@action_label}</a>
      <button :if={@on_action} type="button" class="btn btn--primary" phx-click={@on_action}>
        {@action_label}
      </button>
    </div>
    """
  end

  @doc "A headline number with its unit, delta and comparison period."
  attr :label, :string, required: true
  attr :value, :string, required: true
  attr :unit, :string, default: nil
  attr :delta, :any, default: nil, doc: "number | nil"
  attr :delta_label, :string, default: nil
  attr :hint, :string, default: nil

  def stat(assigns) do
    ~H"""
    <div class="stat">
      <p class="stat__label">{@label}</p>
      <p class="stat__value">
        <span class="stat__number">{@value}</span>
        <span :if={@unit} class="stat__unit">{@unit}</span>
      </p>
      <p :if={@delta || @hint} class="stat__delta">
        <span :if={is_number(@delta)} class={["delta", delta_tone(@delta)]}>
          {delta_arrow(@delta)} {format_delta(@delta)}
        </span>
        <span class="stat__period">{@delta_label || @hint}</span>
      </p>
    </div>
    """
  end

  defp delta_tone(delta) when delta > 0, do: "delta--up"
  defp delta_tone(delta) when delta < 0, do: "delta--down"
  defp delta_tone(_), do: "delta--flat"

  defp delta_arrow(delta) when delta > 0, do: "▲"
  defp delta_arrow(delta) when delta < 0, do: "▼"
  defp delta_arrow(_), do: "▪"

  defp format_delta(delta) when is_number(delta) do
    "#{Float.round(abs(delta) * 1.0, 1)}%"
  end

  @doc "A page heading block: title, supporting line and primary action."
  attr :title, :string, required: true
  attr :sub, :string, default: nil
  slot :actions

  def page_head(assigns) do
    ~H"""
    <header class="page-head">
      <div class="page-head__text">
        <h1 class="page-head__title">{@title}</h1>
        <p :if={@sub} class="page-head__sub">{@sub}</p>
      </div>
      <div :if={@actions != []} class="page-head__actions">
        {render_slot(@actions)}
      </div>
    </header>
    """
  end

  @doc "Confirms a destructive action inline (no custom dialog)."
  attr :label, :string, required: true
  attr :event, :string, required: true
  attr :confirm, :string, required: true
  attr :value, :string, default: nil

  def danger_button(assigns) do
    ~H"""
    <button
      type="button"
      class="btn btn--danger btn--sm"
      phx-click={@event}
      phx-value-id={@value}
      data-confirm={@confirm}
    >
      {@label}
    </button>
    """
  end

  @doc "Minimal inline icon set (stroke=currentColor, 1.6px)."
  attr :name, :string, required: true
  attr :size, :string, default: "20"

  def icon(%{name: "bolt"} = assigns) do
    ~H"""
    <svg class="icon" width={@size} height={@size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <path
        d="M13 2 4.5 13.5H11l-1 8.5 8.5-11.5H12l1-8.5Z"
        stroke="currentColor"
        stroke-width="1.6"
        stroke-linejoin="round"
      />
    </svg>
    """
  end

  def icon(%{name: "road"} = assigns) do
    ~H"""
    <svg class="icon" width={@size} height={@size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <path
        d="M6 3 3.5 21M18 3l2.5 18M12 4v3M12 11v3M12 18v3"
        stroke="currentColor"
        stroke-width="1.6"
        stroke-linecap="round"
      />
    </svg>
    """
  end

  def icon(%{name: "battery"} = assigns) do
    ~H"""
    <svg class="icon" width={@size} height={@size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <rect x="2" y="7" width="17" height="10" rx="2.5" stroke="currentColor" stroke-width="1.6" />
      <path d="M21 10.5v3" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" />
      <rect x="5" y="10" width="7" height="4" fill="currentColor" />
    </svg>
    """
  end

  def icon(%{name: "gauge"} = assigns) do
    ~H"""
    <svg class="icon" width={@size} height={@size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <path d="M4 18a8 8 0 1 1 16 0" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" />
      <path d="M12 18l4.5-5.5" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" />
    </svg>
    """
  end

  def icon(%{name: "plus"} = assigns) do
    ~H"""
    <svg class="icon" width={@size} height={@size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <path d="M12 5v14M5 12h14" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" />
    </svg>
    """
  end

  def icon(%{name: "arrow"} = assigns) do
    ~H"""
    <svg class="icon" width={@size} height={@size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <path
        d="M4 12h15M13 6l6 6-6 6"
        stroke="currentColor"
        stroke-width="1.6"
        stroke-linecap="round"
        stroke-linejoin="round"
      />
    </svg>
    """
  end

  @doc "Translates an Ecto changeset error into a sentence for the field."
  def translate_error({message, opts}) do
    Enum.reduce(opts, message, fn {key, value}, acc ->
      case String.split(acc, "%{#{key}}") do
        [left, right] -> left <> to_string(value) <> right
        _ -> acc
      end
    end)
  end
end
