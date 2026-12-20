defmodule ChargelogWeb.DriveLive.Form do
  @moduledoc """
  The one form for logging and editing a drive, on its own route.

  Validation runs on every change and again on submit; a second submit while the
  first is being written is ignored, and a failed submit keeps everything the
  user typed because the changeset is re-rendered with the same params.
  """

  use ChargelogWeb, :live_view

  alias Chargelog.Logbook
  alias Chargelog.Logbook.Drive

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope

    {:ok,
     socket
     |> assign(:active, :drives)
     |> assign(:vehicles, Logbook.list_vehicles(scope))
     |> assign(:saving, false)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :new, _params) do
    drive = %Drive{
      started_at: DateTime.utc_now() |> DateTime.truncate(:second),
      category: :commute,
      vehicle_id: default_vehicle_id(socket),
      energy_kwh: nil
    }

    socket
    |> assign(:page_title, "Log a drive")
    |> assign(:drive, drive)
    |> assign(
      :form,
      to_form(Logbook.change_drive(socket.assigns.current_scope, drive, %{}), as: :drive)
    )
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    case Logbook.get_drive(socket.assigns.current_scope, id) do
      nil ->
        socket
        |> put_flash(:error, "That drive could not be found.")
        |> push_navigate(to: ~p"/drives")

      drive ->
        socket
        |> assign(:page_title, "Edit drive")
        |> assign(:drive, drive)
        |> assign(
          :form,
          to_form(Logbook.change_drive(socket.assigns.current_scope, drive, %{}), as: :drive)
        )
    end
  end

  @impl true
  def handle_event("validate", %{"drive" => params}, socket) do
    changeset =
      Logbook.change_drive(socket.assigns.current_scope, socket.assigns.drive, params)
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :form, to_form(changeset, as: :drive))}
  end

  def handle_event("save", %{"drive" => params}, socket) do
    if socket.assigns.saving do
      {:noreply, socket}
    else
      socket = assign(socket, :saving, true)
      save(socket, socket.assigns.live_action, params)
    end
  end

  defp save(socket, :new, params) do
    case Logbook.create_drive(socket.assigns.current_scope, params) do
      {:ok, drive} ->
        {:noreply,
         socket
         |> put_flash(:info, "Drive logged: #{drive.start_place} to #{drive.end_place}.")
         |> push_navigate(to: ~p"/drives/#{drive.id}")}

      {:error, changeset} ->
        {:noreply,
         socket
         |> assign(:saving, false)
         |> put_flash(:error, "Please fix the highlighted fields.")
         |> assign(:form, to_form(changeset, as: :drive))}
    end
  end

  defp save(socket, :edit, params) do
    case Logbook.update_drive(socket.assigns.current_scope, socket.assigns.drive, params) do
      {:ok, drive} ->
        {:noreply,
         socket
         |> put_flash(:info, "Drive updated.")
         |> push_navigate(to: ~p"/drives/#{drive.id}")}

      {:error, changeset} ->
        {:noreply,
         socket
         |> assign(:saving, false)
         |> put_flash(:error, "Please fix the highlighted fields.")
         |> assign(:form, to_form(changeset, as: :drive))}
    end
  end

  defp default_vehicle_id(socket),
    do: socket.assigns.vehicles |> List.first() |> then(&(&1 && &1.id))

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} active={@active}>
      <nav class="crumbs" aria-label="Breadcrumb">
        <a class="link" href={~p"/drives"}>Drives</a>
        <span aria-hidden="true">/</span>
        <span aria-current="page">
          {if @live_action == :new, do: "New drive", else: "Edit drive"}
        </span>
      </nav>

      <.page_head
        title={if @live_action == :new, do: "Log a drive", else: "Edit this drive"}
        sub="Distance, duration and energy are what make the efficiency numbers real."
      />

      <section class="card card--form">
        <.form for={@form} id="drive-form" class="stack" phx-change="validate" phx-submit="save">
          <div class="field-row">
            <.select
              field={@form[:vehicle_id]}
              label="Vehicle"
              required
              options={Enum.map(@vehicles, &{&1.name, &1.id})}
              hint={"Cars in your garage: #{length(@vehicles)}"}
            />
            <.select
              field={@form[:category]}
              label="Category"
              options={Enum.map(Drive.categories(), &{Drive.category_label(&1), &1})}
            />
          </div>

          <.input
            field={@form[:started_at]}
            label="Started at"
            type="datetime-local"
            required
            hint="Local time of departure."
          />

          <div class="field-row">
            <.input
              field={@form[:start_place]}
              label="From"
              placeholder="Home — Sagene"
              required
              maxlength="120"
            />
            <.input
              field={@form[:end_place]}
              label="To"
              placeholder="Work — Skøyen"
              required
              maxlength="120"
            />
          </div>

          <div class="field-row field-row--three">
            <.input
              field={@form[:distance_km]}
              label="Distance (km)"
              type="number"
              step="0.1"
              min="0.1"
              required
              inputmode="decimal"
            />
            <.input
              field={@form[:duration_min]}
              label="Duration (min)"
              type="number"
              step="1"
              min="1"
              required
              inputmode="numeric"
            />
            <.input
              field={@form[:energy_kwh]}
              label="Energy used (kWh)"
              type="number"
              step="0.01"
              min="0"
              required
              inputmode="decimal"
              hint="From the trip meter."
            />
          </div>

          <.input
            field={@form[:outside_temp_c]}
            label="Outside temperature (°C)"
            type="number"
            step="0.1"
            inputmode="decimal"
            hint="Optional. Cold drives use more energy."
          />

          <.textarea
            field={@form[:notes]}
            label="Notes"
            rows="4"
            maxlength="1000"
            placeholder="Traffic, weather, load — anything that explains the numbers."
          />

          <div class="form-actions">
            <button
              type="submit"
              class="btn btn--primary"
              phx-disable-with="Saving…"
              disabled={@saving}
            >
              {if @live_action == :new, do: "Log drive", else: "Save changes"}
            </button>
            <a
              class="btn btn--ghost"
              href={if @live_action == :new, do: ~p"/drives", else: ~p"/drives/#{@drive.id}"}
            >
              Cancel
            </a>
          </div>
        </.form>
      </section>
    </Layouts.app>
    """
  end
end
