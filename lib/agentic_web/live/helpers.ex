defmodule AgenticWeb.Live.Helpers do
  @moduledoc """
  Shared helper functions for LiveViews.
  """

  alias Agentic.Accounts

  @doc """
  Gets the current organization for the user from socket assigns.
  If the user has no organization, creates a default one.
  """
  def get_current_organization(socket) do
    case socket.assigns do
      %{current_scope: %{user: user}} when not is_nil(user) ->
        get_or_create_organization(user)

      _ ->
        nil
    end
  end

  defp get_or_create_organization(user) do
    if user.current_organization_id do
      Accounts.get_organization!(user.current_organization_id)
    else
      case Accounts.list_user_organizations(user) do
        [org | _] -> org
        [] -> create_default_organization(user)
      end
    end
  end

  defp create_default_organization(user) do
    case Accounts.create_organization(user, %{name: "My Organization"}) do
      {:ok, org} -> org
      {:error, _} -> nil
    end
  end
end
