defmodule Chargelog.AccountsTest do
  use Chargelog.DataCase, async: false

  alias Chargelog.Accounts

  describe "register_user/1" do
    test "creates an account and stores only a bcrypt hash" do
      assert {:ok, user} =
               Accounts.register_user(%{
                 email: "Ava@Example.com",
                 password: "cenius",
                 password_confirmation: "cenius",
                 display_name: "Ava"
               })

      assert user.email == "Ava@Example.com"
      refute user.hashed_password == "cenius"
      assert String.starts_with?(user.hashed_password, "$2")
      assert Accounts.get_user(user.id).id == user.id
    end

    test "rejects a duplicate email" do
      attrs = %{email: "dup@example.com", password: "cenius", password_confirmation: "cenius"}
      assert {:ok, _user} = Accounts.register_user(attrs)
      assert {:error, changeset} = Accounts.register_user(attrs)

      assert %{email: ["is already registered"]} =
               Ecto.Changeset.traverse_errors(changeset, fn {msg, _opts} -> msg end)
    end

    test "rejects a short password and an invalid email" do
      assert {:error, changeset} =
               Accounts.register_user(%{email: "nope", password: "abc"})

      errors = Ecto.Changeset.traverse_errors(changeset, fn {msg, _opts} -> msg end)
      assert errors[:email]
      assert errors[:password]
    end

    test "defaults the display name to the email local part" do
      assert {:ok, user} =
               Accounts.register_user(%{
                 email: "sam@example.com",
                 password: "cenius",
                 password_confirmation: "cenius"
               })

      assert user.display_name == "sam"
    end
  end

  describe "authenticate/2" do
    setup do
      {:ok, user} =
        Accounts.register_user(%{
          email: "driver@example.com",
          password: "cenius",
          password_confirmation: "cenius"
        })

      %{user: user}
    end

    test "accepts the right password, case-insensitively on the email", %{user: user} do
      assert {:ok, found} = Accounts.authenticate("DRIVER@example.com", "cenius")
      assert found.id == user.id
    end

    test "rejects a wrong password" do
      assert :error = Accounts.authenticate("driver@example.com", "wrong-password")
    end

    test "rejects an unknown address without revealing it exists" do
      assert :error = Accounts.authenticate("nobody@example.com", "cenius")
    end

    test "rejects nil input" do
      assert :error = Accounts.authenticate(nil, nil)
    end
  end
end
