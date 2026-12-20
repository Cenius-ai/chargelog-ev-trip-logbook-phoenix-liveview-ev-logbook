defmodule Chargelog.Accounts.Org do
  @moduledoc """
  A tenant. Every persisted logbook row (vehicle, drive, charging session,
  battery sample, live state) carries the `org_id` it belongs to, and every
  query is filtered by it in addition to the owning user.

  Registering an account creates that account's personal org, so a single-driver
  install works exactly like a shared one.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "orgs" do
    field :name, :string
    field :slug, :string

    has_many :users, Chargelog.Accounts.User
    has_many :vehicles, Chargelog.Logbook.Vehicle
    has_many :drives, Chargelog.Logbook.Drive
    has_many :charging_sessions, Chargelog.Logbook.ChargingSession
    has_many :battery_readings, Chargelog.Logbook.BatteryReading
    has_many :vitals, Chargelog.Logbook.Vitals

    timestamps(type: :utc_datetime)
  end

  def changeset(org, attrs) do
    org
    |> cast(attrs, [:name, :slug])
    |> validate_required([:name, :slug])
    |> validate_format(:slug, ~r/^[a-z0-9-]{3,60}$/,
      message: "may only contain lowercase letters, numbers and hyphens"
    )
    |> unique_constraint(:slug, message: "is already taken")
    |> check_constraint(:name, name: :orgs_name_check)
  end

  @doc """
  A slug-safe org name from a display name or email local part.
  """
  def slugify(value) when is_binary(value) do
    value
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
    |> String.slice(0, 50)
    |> case do
      "" -> "garage"
      slug -> slug
    end
  end
end
