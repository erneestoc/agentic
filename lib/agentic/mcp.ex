defmodule Agentic.MCP do
  @moduledoc """
  Context for managing MCP (Model Context Protocol) server configurations.

  Provides CRUD operations for MCP server configs with connectivity validation
  on create/update operations per CONTEXT.md decision.
  """

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.MCP.{ServerConfig, ConnectionManager, Client}
  alias Agentic.Accounts.Organization

  require Logger

  ## Server Configuration CRUD

  @doc """
  Lists all MCP servers for an organization.

  ## Options

    * `:workflow_id` - Filter by workflow scope:
      * `nil` (default) - Only org-level servers (workflow_id is nil)
      * `:all` - All servers (org-level and workflow-specific)
      * `id` - Servers available to a specific workflow (includes org-level)
  """
  @spec list_servers(Organization.t(), keyword()) :: [ServerConfig.t()]
  def list_servers(%Organization{} = org, opts \\ []) do
    workflow_id = Keyword.get(opts, :workflow_id)

    query = from(s in ServerConfig, where: s.organization_id == ^org.id)

    query =
      case workflow_id do
        nil -> from(s in query, where: is_nil(s.workflow_id))
        :all -> query
        id -> from(s in query, where: s.workflow_id == ^id or is_nil(s.workflow_id))
      end

    Repo.all(query)
  end

  @doc """
  Gets a single MCP server by ID. Raises if not found.
  """
  @spec get_server!(String.t()) :: ServerConfig.t()
  def get_server!(id), do: Repo.get!(ServerConfig, id)

  @doc """
  Gets a single MCP server by ID, scoped to organization.
  Raises if not found or not in organization.
  """
  @spec get_server_for_org!(Organization.t(), String.t()) :: ServerConfig.t()
  def get_server_for_org!(%Organization{} = org, id) do
    Repo.get_by!(ServerConfig, id: id, organization_id: org.id)
  end

  @doc """
  Creates an MCP server configuration.
  Validates connectivity before saving (per CONTEXT.md decision).
  """
  @spec create_server(Organization.t(), map()) ::
          {:ok, ServerConfig.t()} | {:error, Ecto.Changeset.t()}
  def create_server(%Organization{} = org, attrs) do
    changeset =
      %ServerConfig{organization_id: org.id}
      |> ServerConfig.changeset(attrs)

    if changeset.valid? do
      case validate_connectivity(changeset) do
        :ok ->
          Repo.insert(changeset)

        {:error, reason} ->
          {:error, Ecto.Changeset.add_error(changeset, :config, "Connection failed: #{reason}")}
      end
    else
      {:error, changeset}
    end
  end

  @doc """
  Creates an MCP server configuration without connectivity validation.
  Useful for testing or when server may be temporarily unavailable.
  """
  @spec create_server_without_validation(Organization.t(), map()) ::
          {:ok, ServerConfig.t()} | {:error, Ecto.Changeset.t()}
  def create_server_without_validation(%Organization{} = org, attrs) do
    %ServerConfig{organization_id: org.id}
    |> ServerConfig.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates an MCP server configuration.
  Validates connectivity if transport config changed.
  """
  @spec update_server(ServerConfig.t(), map()) ::
          {:ok, ServerConfig.t()} | {:error, Ecto.Changeset.t()}
  def update_server(%ServerConfig{} = server, attrs) do
    changeset = ServerConfig.changeset(server, attrs)

    transport_changed? =
      Ecto.Changeset.changed?(changeset, :transport_type) or
        Ecto.Changeset.changed?(changeset, :config) or
        Ecto.Changeset.changed?(changeset, :auth_token)

    if changeset.valid? and transport_changed? do
      case validate_connectivity(changeset) do
        :ok ->
          # Stop existing client if running
          ConnectionManager.stop_client(server.id)
          Repo.update(changeset)

        {:error, reason} ->
          {:error, Ecto.Changeset.add_error(changeset, :config, "Connection failed: #{reason}")}
      end
    else
      Repo.update(changeset)
    end
  end

  @doc """
  Deletes an MCP server configuration.
  Stops the client process if running.
  """
  @spec delete_server(ServerConfig.t()) :: {:ok, ServerConfig.t()} | {:error, Ecto.Changeset.t()}
  def delete_server(%ServerConfig{} = server) do
    ConnectionManager.stop_client(server.id)
    Repo.delete(server)
  end

  @doc """
  Returns changeset for an MCP server.
  """
  @spec change_server(ServerConfig.t(), map()) :: Ecto.Changeset.t()
  def change_server(%ServerConfig{} = server, attrs \\ %{}) do
    ServerConfig.changeset(server, attrs)
  end

  ## Connectivity Validation

  @doc """
  Validates connectivity to an MCP server by attempting to connect and list tools.
  Returns :ok on success, {:error, reason} on failure.

  This is used internally but exposed for testing/debugging purposes.
  """
  @spec validate_connectivity(Ecto.Changeset.t() | ServerConfig.t()) ::
          :ok | {:error, String.t()}
  def validate_connectivity(%Ecto.Changeset{} = changeset) do
    server = Ecto.Changeset.apply_changes(changeset)
    # Generate a temporary ID for the test connection if not present
    server =
      if server.id do
        server
      else
        %{server | id: Ecto.UUID.generate()}
      end

    do_validate_connectivity(server)
  end

  def validate_connectivity(%ServerConfig{} = server) do
    do_validate_connectivity(server)
  end

  defp do_validate_connectivity(server) do
    case ConnectionManager.start_client(server) do
      {:ok, _pid} ->
        result =
          try do
            case Client.list_tools(timeout: 10_000) do
              {:ok, _tools} -> :ok
              {:error, reason} -> {:error, inspect(reason)}
            end
          rescue
            e -> {:error, Exception.message(e)}
          after
            # Always stop the test client
            ConnectionManager.stop_client(server.id)
          end

        result

      {:error, reason} ->
        {:error, inspect(reason)}
    end
  end
end
