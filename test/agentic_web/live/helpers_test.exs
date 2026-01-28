defmodule AgenticWeb.Live.HelpersTest do
  use Agentic.DataCase, async: true

  alias AgenticWeb.Live.Helpers
  import Agentic.Factory

  describe "get_current_organization/1" do
    test "returns nil when no current_scope in assigns" do
      socket = %{assigns: %{}}
      assert Helpers.get_current_organization(socket) == nil
    end

    test "returns nil when current_scope has nil user" do
      socket = %{assigns: %{current_scope: %{user: nil}}}
      assert Helpers.get_current_organization(socket) == nil
    end

    test "returns organization for user with current_organization_id" do
      user = insert(:user)
      {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "My Org"})
      user = Agentic.Repo.get!(Agentic.Accounts.User, user.id)

      socket = %{assigns: %{current_scope: %{user: user}}}
      result = Helpers.get_current_organization(socket)

      assert result.id == org.id
    end

    test "returns first organization for user without current_organization_id" do
      user = insert(:user)
      {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Org One"})

      # Clear current_organization_id
      Agentic.Repo.update!(Ecto.Changeset.change(user, %{current_organization_id: nil}))
      user = Agentic.Repo.get!(Agentic.Accounts.User, user.id)

      socket = %{assigns: %{current_scope: %{user: user}}}
      result = Helpers.get_current_organization(socket)

      assert result.id == org.id
    end

    test "creates default organization for user with no organizations" do
      user = insert(:user)

      socket = %{assigns: %{current_scope: %{user: user}}}
      result = Helpers.get_current_organization(socket)

      assert result != nil
      assert result.name == "My Organization"
    end
  end
end
