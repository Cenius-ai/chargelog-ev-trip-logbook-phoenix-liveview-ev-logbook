defmodule Chargelog.Logbook.ChargingSession do
  @moduledoc """
  A charging session: how much energy went in, what it cost and where from.

  Money is stored as integer cents (`cost_cents`) — never a float — while the
  form works with a currency amount in the virtual `cost` field.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @charger_types [:home, :supercharger, :destination, :public]

  @type t :: %__MODULE__{}

  schema "charging_sessions" do
    field :started_at, :utc_datetime
    field :ended_at, :utc_datetime
    field :kwh_added, :float
    field :cost_cents, :integer
    field :cost, :float, virtual: true
    field :charger_type, Ecto.Enum, values: @charger_types, default: :home
    field :location, :string
    field :soc_start, :integer
    field :soc_end, :integer

    belongs_to :org, Chargelog.Accounts.Org
    belongs_to :user, Chargelog.Accounts.User
    belongs_to :vehicle, Chargelog.Logbook.Vehicle

    timestamps(type: :utc_datetime)
  end

  @doc "Allowed charger types, for selects."
  def charger_types, do: @charger_types

  @doc "Human label for a charger type."
  def charger_label(:home), do: "Home"
  def charger_label(:supercharger), do: "Supercharger"
  def charger_label(:destination), do: "Destination"
  def charger_label(:public), do: "Public AC"
  def charger_label(_), do: "Other"

  @doc """
  Changeset for creating or updating a charging session.

  `vehicle_ids` bounds the selectable vehicle to the caller's own garage.
  """
  def changeset(session, attrs, vehicle_ids \\ nil) do
    session
    |> cast(attrs, [
      :vehicle_id,
      :started_at,
      :ended_at,
      :kwh_added,
      :cost,
      :charger_type,
      :location,
      :soc_start,
      :soc_end
    ])
    |> validate_required([:vehicle_id, :started_at, :kwh_added, :charger_type, :location])
    |> validate_number(:kwh_added, greater_than: 0, less_than_or_equal_to: 250)
    |> validate_number(:cost, greater_than_or_equal_to: 0, less_than: 10_000)
    |> validate_number(:soc_start, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:soc_end, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_length(:location, max: 120)
    |> validate_inclusion(:charger_type, @charger_types)
    |> validate_vehicle_ownership(vehicle_ids)
    |> validate_soc_order()
    |> validate_time_order()
    |> check_constraint(:kwh_added, name: :charging_sessions_kwh_positive)
    |> check_constraint(:cost_cents, name: :charging_sessions_cost_non_negative)
    |> put_cost_cents()
  end

  defp validate_vehicle_ownership(changeset, nil), do: changeset

  defp validate_vehicle_ownership(changeset, vehicle_ids) do
    validate_change(changeset, :vehicle_id, fn :vehicle_id, id ->
      if id in vehicle_ids, do: [], else: [vehicle_id: "is not in your garage"]
    end)
  end

  defp validate_soc_order(changeset) do
    start_soc = get_field(changeset, :soc_start)
    end_soc = get_field(changeset, :soc_end)

    if is_number(start_soc) and is_number(end_soc) and end_soc < start_soc do
      add_error(changeset, :soc_end, "must be at or above the starting charge")
    else
      changeset
    end
  end

  defp validate_time_order(changeset) do
    started = get_field(changeset, :started_at)
    ended = get_field(changeset, :ended_at)

    if match?(%DateTime{}, started) and match?(%DateTime{}, ended) and
         DateTime.compare(ended, started) == :lt do
      add_error(changeset, :ended_at, "must be after the start time")
    else
      changeset
    end
  end

  defp put_cost_cents(changeset) do
    case get_field(changeset, :cost) do
      nil -> changeset
      cost when is_number(cost) -> put_change(changeset, :cost_cents, round(cost * 100))
      _ -> changeset
    end
  end

  @doc "Seeds the virtual currency field from the stored cents, for forms."
  def with_form_cost(%__MODULE__{} = session) do
    %{session | cost: session.cost_cents && Float.round(session.cost_cents / 100, 2)}
  end

  @doc "Currency amount as a float, `0.0` when unset."
  def cost_amount(%__MODULE__{cost_cents: nil}), do: 0.0
  def cost_amount(%__MODULE__{cost_cents: cents}), do: cents / 100

  @doc "Price per kWh, guarded against a zero energy amount."
  def price_per_kwh(cents, kwh) when is_number(cents) and is_number(kwh) and kwh > 0 do
    Float.round(cents / 100 / kwh, 2)
  end

  def price_per_kwh(_cents, _kwh), do: nil
end
