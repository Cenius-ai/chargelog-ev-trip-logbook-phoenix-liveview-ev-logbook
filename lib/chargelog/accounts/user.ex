defmodule Chargelog.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{}

  @roles [:admin, :owner, :member]

  schema "users" do
    field :email, :string
    field :display_name, :string
    field :role, Ecto.Enum, values: @roles, default: :member
    field :hashed_password, :string, redact: true
    field :password, :string, virtual: true, redact: true
    field :password_confirmation, :string, virtual: true, redact: true

    belongs_to :org, Chargelog.Accounts.Org
    has_many :vehicles, Chargelog.Logbook.Vehicle
    has_many :drives, Chargelog.Logbook.Drive
    has_many :charging_sessions, Chargelog.Logbook.ChargingSession

    timestamps(type: :utc_datetime)
  end

  @doc "Roles a member can hold. Only `:admin` may write vehicles."
  def roles, do: @roles

  @doc "True when the account may change the garage."
  def admin?(%__MODULE__{role: :admin}), do: true
  def admin?(%__MODULE__{}), do: false

  @doc """
  Changeset used to register a user and to change a password.

  `:role` is deliberately **not** castable: the account that registers becomes
  the admin of a fresh org, and no form can hand out a role.
  """
  def registration_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:email, :display_name, :password, :password_confirmation])
    |> validate_required([:email, :password])
    |> validate_format(:email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
      message: "must be a valid email address"
    )
    |> validate_length(:email, max: 160)
    |> validate_length(:password, min: 5, max: 72)
    |> validate_confirmation(:password, message: "does not match the password")
    |> maybe_set_display_name()
    |> unique_constraint(:email, message: "is already registered")
    |> put_role(Keyword.get(opts, :role, :admin))
    |> hash_password(Keyword.get(opts, :hash, true))
  end

  @doc "Changeset for an existing member of an org (seeds, admin tooling)."
  def member_changeset(user, attrs) do
    user
    |> cast(attrs, [:email, :display_name, :role])
    |> validate_required([:email])
    |> validate_inclusion(:role, @roles)
    |> unique_constraint(:email, message: "is already registered")
  end

  defp put_role(changeset, role) when role in @roles, do: put_change(changeset, :role, role)
  defp put_role(changeset, _role), do: changeset

  defp maybe_set_display_name(changeset) do
    case get_field(changeset, :display_name) do
      blank when blank in [nil, ""] ->
        case get_field(changeset, :email) do
          nil -> changeset
          email -> put_change(changeset, :display_name, email |> String.split("@") |> hd())
        end

      _ ->
        changeset
    end
  end

  defp hash_password(changeset, false), do: changeset

  defp hash_password(changeset, true) do
    case get_change(changeset, :password) do
      nil -> changeset
      password -> put_change(changeset, :hashed_password, Bcrypt.hash_pwd_salt(password))
    end
  end
end
