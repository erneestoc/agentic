defmodule Agentic.MCP.ServerConfig do
  @moduledoc """
  Ecto schema for MCP server configurations.

  Stores connection details for MCP servers that can be used by workflows.
  Supports both stdio (local processes) and HTTP (remote servers) transports.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @transport_types ~w(stdio http)
  @statuses ~w(inactive active error)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "mcp_servers" do
    field :name, :string
    field :transport_type, :string
    field :config, :map, default: %{}
    field :auth_token, :string
    field :status, :string, default: "inactive"
    field :last_connected_at, :utc_datetime

    belongs_to :organization, Agentic.Accounts.Organization
    belongs_to :workflow, Agentic.Workflows.Workflow

    timestamps(type: :utc_datetime)
  end

  @doc """
  Changeset for creating or updating an MCP server configuration.

  ## Config structure by transport_type

  For stdio:
    - command: string (required) - executable to run
    - args: list of strings - command line arguments
    - env: map - environment variables

  For http:
    - url: string (required) - base URL for the MCP server
    - headers: list of [key, value] pairs - additional headers
  """
  def changeset(server_config, attrs) do
    server_config
    |> cast(attrs, [
      :name,
      :transport_type,
      :config,
      :auth_token,
      :status,
      :last_connected_at,
      :organization_id,
      :workflow_id
    ])
    |> validate_required([:name, :transport_type, :organization_id])
    |> validate_inclusion(:transport_type, @transport_types)
    |> validate_inclusion(:status, @statuses)
    |> validate_config()
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:workflow_id)
    |> unique_constraint([:organization_id, :name],
      name: :mcp_servers_organization_id_name_index,
      message: "server name already exists in this organization"
    )
  end

  defp validate_config(changeset) do
    transport_type = get_field(changeset, :transport_type)
    config = get_field(changeset, :config) || %{}

    case transport_type do
      "stdio" ->
        if is_binary(config["command"]) and config["command"] != "" do
          changeset
        else
          add_error(changeset, :config, "stdio transport requires 'command' in config")
        end

      "http" ->
        if is_binary(config["url"]) and config["url"] != "" do
          changeset
        else
          add_error(changeset, :config, "http transport requires 'url' in config")
        end

      _ ->
        changeset
    end
  end

  def transport_types, do: @transport_types
  def statuses, do: @statuses
end
