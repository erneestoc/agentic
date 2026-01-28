defmodule Agentic.Repo.Migrations.CreateMcpServers do
  use Ecto.Migration

  def change do
    create table(:mcp_servers, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :workflow_id, references(:workflows, type: :binary_id, on_delete: :delete_all)
      add :name, :string, null: false
      add :transport_type, :string, null: false
      add :config, :map, default: %{}
      add :auth_token, :string
      add :status, :string, null: false, default: "inactive"
      add :last_connected_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:mcp_servers, [:organization_id])
    create index(:mcp_servers, [:workflow_id])
    create unique_index(:mcp_servers, [:organization_id, :name])
  end
end
