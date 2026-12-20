defmodule Chargelog.Scope do
  @moduledoc """
  The authenticated actor every data-access function is scoped to.

  A scope carries both the signed-in `user` and that user's `org`. Nothing in
  the contexts trusts an id coming from the client: the owner and the tenant are
  always taken from here, which is built from the signed session.
  """

  alias Chargelog.Accounts.{Org, User}
  alias Chargelog.Repo

  @enforce_keys [:user]
  defstruct [:user, :org]

  @type t :: %__MODULE__{user: User.t(), org: Org.t() | nil}

  @doc "Builds a scope from a user struct, resolving the tenant when needed."
  @spec for_user(User.t() | nil) :: t() | nil
  def for_user(%User{} = user) do
    %__MODULE__{user: user, org: fetch_org(user)}
  end

  def for_user(nil), do: nil

  @doc "The tenant id, `nil` when an account predates orgs."
  def org_id(%__MODULE__{org: %Org{id: id}}), do: id
  def org_id(%__MODULE__{}), do: nil

  @doc "True when the signed-in account may change the garage."
  def admin?(%__MODULE__{user: user}), do: User.admin?(user)

  defp fetch_org(%User{org: %Org{} = org}), do: org

  defp fetch_org(%User{org_id: nil}), do: nil

  defp fetch_org(%User{org_id: id}) do
    case Repo.get(Org, id) do
      %Org{} = org -> org
      nil -> nil
    end
  end
end
