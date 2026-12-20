defmodule Chargelog.Accounts do
  @moduledoc """
  Account records: registration, credential checks and user lookup.

  Registering an account creates a personal `Chargelog.Accounts.Org` for it and
  makes that account the org's admin — the only role allowed to change the
  garage. Passwords are hashed with bcrypt through `Bcrypt` and compared with
  `Bcrypt.verify_pass/2`. A login attempt for an unknown address still costs a
  bcrypt round (`Bcrypt.no_user_verify/0`) so response timing does not reveal
  whether an account exists, and the caller gets the same error either way.
  """

  import Ecto.Query, warn: false

  alias Chargelog.Repo
  alias Chargelog.Accounts.{Org, User}

  @doc """
  Registers a user. Returns `{:error, changeset}` for invalid input.

  The account becomes the admin of a new org, and gets one vehicle so the app is
  immediately usable: drives and charging sessions are recorded against a car,
  and an account with an empty garage could not log anything.
  """
  @spec register_user(map()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def register_user(attrs) do
    changeset = User.registration_changeset(%User{}, attrs)

    if changeset.valid? do
      insert_with_org(changeset)
    else
      {:error, changeset}
    end
  end

  # The org and the account are created together: an account always lives inside
  # a tenant. Both go through `Repo.insert/1` (never `insert!`), because a
  # duplicate email is a *database constraint* failure — it has to come back as
  # `{:error, changeset}` instead of raising.
  defp insert_with_org(changeset) do
    result =
      Repo.transaction(fn ->
        org = create_personal_org(changeset)
        changeset = Ecto.Changeset.put_change(changeset, :org_id, org.id)

        case Repo.insert(changeset) do
          {:ok, user} ->
            create_starter_vehicle(user, org)
            user

          {:error, failed} ->
            Repo.rollback(failed)
        end
      end)

    case result do
      {:ok, user} -> {:ok, Repo.preload(user, :org)}
      {:error, %Ecto.Changeset{} = failed} -> {:error, failed}
    end
  end

  defp create_personal_org(changeset) do
    name =
      Ecto.Changeset.get_field(changeset, :display_name) ||
        changeset |> Ecto.Changeset.get_field(:email) |> to_string() |> String.split("@") |> hd()

    base = Org.slugify(name)
    slug = unique_slug(base, 1)

    %Org{}
    |> Org.changeset(%{name: name <> "'s garage", slug: slug})
    |> Repo.insert!()
  end

  defp unique_slug(base, attempt) do
    candidate = if attempt == 1, do: base, else: "#{base}-#{attempt}"

    if Repo.exists?(from o in Org, where: o.slug == ^candidate) do
      unique_slug(base, attempt + 1)
    else
      candidate
    end
  end

  defp create_starter_vehicle(%User{} = user, %Org{} = org) do
    Chargelog.Logbook.create_vehicle(Chargelog.Scope.for_user(%{user | org: org}), %{
      name: "My EV",
      model: "Electric vehicle",
      trim: "Add your model in the README",
      battery_kwh: 75.0,
      rated_range_km: 500.0
    })
  end

  @doc """
  Verifies an email/password pair.

  Returns `{:ok, user}` or `:error`; never says which part was wrong.
  """
  @spec authenticate(String.t() | nil, String.t() | nil) :: {:ok, User.t()} | :error
  def authenticate(email, password) when is_binary(email) and is_binary(password) do
    case get_user_by_email(email) do
      %User{hashed_password: hash} = user ->
        if Bcrypt.verify_pass(password, hash), do: {:ok, user}, else: :error

      nil ->
        Bcrypt.no_user_verify()
        :error
    end
  end

  def authenticate(_email, _password), do: :error

  @doc "Fetches a user by primary key (with its org), `nil` when missing."
  @spec get_user(term()) :: User.t() | nil
  def get_user(nil), do: nil
  def get_user(id), do: Repo.get(User, id) |> Repo.preload(:org)

  @doc "Fetches a user by email (case-insensitive), `nil` when missing."
  @spec get_user_by_email(String.t()) :: User.t() | nil
  def get_user_by_email(email) when is_binary(email) do
    Repo.get_by(User, email: String.trim(email) |> String.downcase()) |> Repo.preload(:org)
  end

  @doc "Returns the number of registered accounts (used by the boot seeder)."
  @spec count_users() :: non_neg_integer()
  def count_users, do: Repo.aggregate(User, :count, :id)

  @doc "Returns the number of orgs (used by the boot seeder)."
  @spec count_orgs() :: non_neg_integer()
  def count_orgs, do: Repo.aggregate(Org, :count, :id)

  @doc """
  Finds or creates an org by slug. Used by the seeds so re-running them never
  duplicates a tenant.
  """
  @spec ensure_org(String.t(), String.t()) :: Org.t()
  def ensure_org(name, slug) do
    case Repo.get_by(Org, slug: slug) do
      %Org{} = org ->
        org

      nil ->
        %Org{}
        |> Org.changeset(%{name: name, slug: slug})
        |> Repo.insert!()
    end
  end

  @doc """
  Finds or creates a member of an org.

  The password goes through the same bcrypt path as registration.
  """
  @spec ensure_member(Org.t(), map()) :: User.t()
  def ensure_member(%Org{} = org, attrs) do
    email = attrs.email |> String.downcase()

    case Repo.get_by(User, email: email) do
      %User{} = user ->
        Repo.preload(user, :org)

      nil ->
        %User{}
        |> User.registration_changeset(attrs, role: Map.get(attrs, :role, :member))
        |> Ecto.Changeset.put_change(:org_id, org.id)
        |> Repo.insert!()
        |> Repo.preload(:org)
    end
  end
end
