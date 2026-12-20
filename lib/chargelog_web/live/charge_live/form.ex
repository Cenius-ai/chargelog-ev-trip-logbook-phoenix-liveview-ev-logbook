defmodule ChargelogWeb.ChargeLive.Form do
  @moduledoc """
  Log or edit a charging session. kWh, currency amount and charger type are the
  three numbers the cost analytics are built from.
  """

  use ChargelogWeb, :live_view

  alias Chargelog.Logbook
  alias Chargelog.Logbook.ChargingSession

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope

    {:ok,
     socket
     |> assign(:active, :charging)
     |> assign(:vehicles, Logbook.list_vehicles(scope))
     |> assign(:saving, false)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :new, _params) do
    session = %ChargingSession{
      started_at: DateTime.utc_now() |> DateTime.truncate(:second),
      charger_type: :home,
      vehicle_id: default_vehicle_id(socket),
      cost: 0.0
    }

    socket
    |> assign(:page_title, "Add charging")
    |> assign(:session, session)
    |> assign(
      :form,
      to_form(Logbook.change_charging_session(socket.assigns.current_scope, session, %{}),
        as: :charging_session
      )
    )
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    case Logbook.get_charging_session(socket.assigns.current_scope, id) do
      nil ->
        socket
        |> put_flash(:error, "That charging session could not be found.")
        |> push_navigate(to: ~p"/charging")

      session ->
        socket
        |> assign(:page_title, "Edit charging session")
        |> assign(:session, session)
        |> assign(
          :form,
          to_form(
            Logbook.change_charging_session(socket.assigns.current_scope, session, %{}),
            as: :charging_session
          )
        )
    end
  end

  @impl true
  def handle_event("validate", %{"charging_session" => params}, socket) do
    changeset =
      Logbook.change_charging_session(
        socket.assigns.current_scope,
        socket.assigns.session,
        params
      )
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :form, to_form(changeset, as: :charging_session))}
  end

  def handle_event("save", %{"charging_session" => params}, socket) do
    if socket.assigns.saving do
      {:noreply, socket}
    else
      socket = assign(socket, :saving, true)
      save(socket, socket.assigns.live_action, params)
    end
  end

  defp save(socket, :new, params) do
    case Logbook.create_charging_session(socket.assigns.current_scope, params) do
      {:ok, session} ->
        {:noreply,
         socket
         |> put_flash(:info, "Charging logged at #{session.location}.")
         |> push_navigate(to: ~p"/charging/#{session.id}")}

      {:error, changeset} ->
        {:noreply,
         socket
         |> assign(:saving, false)
         |> put_flash(:error, "Please fix the highlighted fields.")
         |> assign(:form, to_form(changeset, as: :charging_session))}
    end
  end

  defp save(socket, :edit, params) do
    case Logbook.update_charging_session(
           socket.assigns.current_scope,
           socket.assigns.session,
           params
         ) do
      {:ok, session} ->
        {:noreply,
         socket
         |> put_flash(:info, "Charging session updated.")
         |> push_navigate(to: ~p"/charging/#{session.id}")}

      {:error, changeset} ->
        {:noreply,
         socket
         |> assign(:saving, false)
         |> put_flash(:error, "Please fix the highlighted fields.")
         |> assign(:form, to_form(changeset, as: :charging_session))}
    end
  end

  defp default_vehicle_id(socket),
    do: socket.assigns.vehicles |> List.first() |> then(&(&1 && &1.id))

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} active={@active}>
      <nav class="crumbs" aria-label="Breadcrumb">
        <a class="link" href={~p"/charging"}>Charging</a>
        <span aria-hidden="true">/</span>
        <span aria-current="page">
          {if @live_action == :new, do: "New session", else: "Edit session"}
        </span>
      </nav>

      <.page_head
        title={if @live_action == :new, do: "Add a charging session", else: "Edit this session"}
        sub="Everything the cost and energy analytics need."
      />

      <section class="card card--form">
        <.form
          for={@form}
          id="charge-form"
          class="stack"
          phx-change="validate"
          phx-submit="save"
        >
          <div class="field-row">
            <.select
              field={@form[:vehicle_id]}
              label="Vehicle"
              required
              options={Enum.map(@vehicles, &{&1.name, &1.id})}
            />
            <.select
              field={@form[:charger_type]}
              label="Charger type"
              required
              options={
                Enum.map(ChargingSession.charger_types(), &{ChargingSession.charger_label(&1), &1})
              }
            />
          </div>

          <.input
            field={@form[:location]}
            label="Location"
            placeholder="Home — Sagene (11 kW AC)"
            required
            maxlength="120"
          />

          <div class="field-row">
            <.input
              field={@form[:started_at]}
              label="Started at"
              type="datetime-local"
              required
            />
            <.input
              field={@form[:ended_at]}
              label="Ended at"
              type="datetime-local"
              hint="Optional."
            />
          </div>

          <div class="field-row field-row--three">
            <.input
              field={@form[:kwh_added]}
              label="Energy added (kWh)"
              type="number"
              step="0.1"
              min="0.1"
              required
              inputmode="decimal"
            />
            <.input
              field={@form[:cost]}
              label="Cost (€)"
              type="number"
              step="0.01"
              min="0"
              inputmode="decimal"
              hint="Total paid for this session."
            />
            <div class="field">
              <span class="field__label">Price per kWh</span>
              <p class="field__static">{live_price(@form)}</p>
              <p class="field__hint">Calculated from cost ÷ kWh.</p>
            </div>
          </div>

          <div class="field-row">
            <.input
              field={@form[:soc_start]}
              label="Charge before (%)"
              type="number"
              min="0"
              max="100"
              step="1"
              inputmode="numeric"
              hint="Optional."
            />
            <.input
              field={@form[:soc_end]}
              label="Charge after (%)"
              type="number"
              min="0"
              max="100"
              step="1"
              inputmode="numeric"
              hint="Optional."
            />
          </div>

          <div class="form-actions">
            <button
              type="submit"
              class="btn btn--primary"
              phx-disable-with="Saving…"
              disabled={@saving}
            >
              {if @live_action == :new, do: "Add session", else: "Save changes"}
            </button>
            <a
              class="btn btn--ghost"
              href={if @live_action == :new, do: ~p"/charging", else: ~p"/charging/#{@session.id}"}
            >
              Cancel
            </a>
          </div>
        </.form>
      </section>
    </Layouts.app>
    """
  end

  defp live_price(form) do
    kwh = to_number(form[:kwh_added].value)
    cost = to_number(form[:cost].value)

    if is_number(kwh) and kwh > 0 and is_number(cost) do
      ChargelogWeb.Format.price_per_kwh(round(cost * 100), kwh)
    else
      "—"
    end
  end

  defp to_number(nil), do: nil
  defp to_number(value) when is_number(value), do: value * 1.0

  defp to_number(value) when is_binary(value) do
    case Float.parse(value) do
      {number, _rest} -> number
      :error -> nil
    end
  end

  defp to_number(_value), do: nil
end
