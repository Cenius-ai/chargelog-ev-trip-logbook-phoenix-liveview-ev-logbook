defmodule Chargelog.Logbook.Drive do
  @moduledoc """
  One logged trip: how far, how long, how much energy.

  Efficiency is derived, never stored: `energy_kwh * 1000 / distance_km`. The
  database also carries a CHECK constraint for the denominators so a bad seed or
  a raw UPDATE cannot create a record that divides by zero.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @categories [:commute, :road_trip, :errand, :business, :weekend]

  @type t :: %__MODULE__{}

  schema "drives" do
    field :started_at, :utc_datetime
    field :distance_km, :float
    field :duration_min, :integer
    field :energy_kwh, :float
    field :category, Ecto.Enum, values: @categories, default: :commute
    field :start_place, :string
    field :end_place, :string
    field :soc_start, :integer
    field :soc_end, :integer
    field :outside_temp_c, :float
    field :notes, :string
    field :avg_wh_per_km, :float, virtual: true
    field :avg_speed_kmh, :float, virtual: true

    belongs_to :org, Chargelog.Accounts.Org
    belongs_to :user, Chargelog.Accounts.User
    belongs_to :vehicle, Chargelog.Logbook.Vehicle

    timestamps(type: :utc_datetime)
  end

  @doc "Allowed categories, for selects."
  def categories, do: @categories

  @doc "Human label for a category."
  def category_label(:commute), do: "Commute"
  def category_label(:road_trip), do: "Road trip"
  def category_label(:errand), do: "Errand"
  def category_label(:business), do: "Business"
  def category_label(:weekend), do: "Weekend"
  def category_label(_), do: "Other"

  @doc """
  Changeset for creating or updating a drive.

  `vehicle_ids` scopes the selectable vehicle to the caller's own garage, so a
  forged `vehicle_id` is rejected by validation rather than written.
  """
  def changeset(drive, attrs, vehicle_ids \\ nil) do
    drive
    |> cast(attrs, [
      :vehicle_id,
      :started_at,
      :distance_km,
      :duration_min,
      :energy_kwh,
      :category,
      :start_place,
      :end_place,
      :soc_start,
      :soc_end,
      :outside_temp_c,
      :notes
    ])
    |> validate_required([
      :vehicle_id,
      :started_at,
      :distance_km,
      :duration_min,
      :energy_kwh,
      :start_place,
      :end_place
    ])
    |> validate_number(:distance_km, greater_than: 0, less_than_or_equal_to: 2000)
    |> validate_number(:duration_min, greater_than: 0, less_than_or_equal_to: 2880)
    |> validate_number(:energy_kwh,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 250
    )
    |> validate_number(:soc_start, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:soc_end, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_length(:start_place, max: 120)
    |> validate_length(:end_place, max: 120)
    |> validate_length(:notes, max: 1000)
    |> validate_inclusion(:category, @categories)
    |> validate_vehicle_ownership(vehicle_ids)
    |> check_constraint(:distance_km, name: :drives_distance_positive)
    |> check_constraint(:duration_min, name: :drives_duration_positive)
    |> check_constraint(:energy_kwh, name: :drives_energy_non_negative)
    |> check_constraint(:soc_start, name: :drives_soc_start_range)
    |> check_constraint(:soc_end, name: :drives_soc_end_range)
    |> compute_derived()
  end

  defp validate_vehicle_ownership(changeset, nil), do: changeset

  defp validate_vehicle_ownership(changeset, vehicle_ids) do
    validate_change(changeset, :vehicle_id, fn :vehicle_id, id ->
      if id in vehicle_ids, do: [], else: [vehicle_id: "is not in your garage"]
    end)
  end

  defp compute_derived(changeset) do
    distance = get_field(changeset, :distance_km)
    energy = get_field(changeset, :energy_kwh)
    minutes = get_field(changeset, :duration_min)

    changeset
    |> put_change(:avg_wh_per_km, efficiency(energy, distance))
    |> put_change(:avg_speed_kmh, speed(distance, minutes))
  end

  @doc "Wh per km, guarded against a zero distance."
  def efficiency(energy_kwh, distance_km)
      when is_number(energy_kwh) and is_number(distance_km) and distance_km > 0 do
    Float.round(energy_kwh * 1000 / distance_km, 1)
  end

  def efficiency(_energy_kwh, _distance_km), do: nil

  @doc """
  Returns the drive with its derived metrics filled in.

  They are virtual fields: cheap to compute, impossible to get out of sync with
  the stored distance/energy pair.
  """
  def with_derived(%__MODULE__{} = drive) do
    %{
      drive
      | avg_wh_per_km: efficiency(drive.energy_kwh, drive.distance_km),
        avg_speed_kmh: speed(drive.distance_km, drive.duration_min)
    }
  end

  @doc "Average speed in km/h, guarded against a zero duration."
  def speed(distance_km, minutes)
      when is_number(distance_km) and is_number(minutes) and minutes > 0 do
    Float.round(distance_km / (minutes / 60), 1)
  end

  def speed(_distance_km, _minutes), do: nil
end
