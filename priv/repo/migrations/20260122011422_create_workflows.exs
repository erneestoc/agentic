defmodule Agentic.Repo.Migrations.CreateWorkflows do
  use Ecto.Migration

  def change do
    create table(:workflows, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :name, :string, null: false
      add :description, :text
      add :status, :string, null: false, default: "draft"
      add :version, :integer, null: false, default: 1
      add :settings, :map, default: %{}

      timestamps(type: :utc_datetime)
    end

    create index(:workflows, [:organization_id])
    create index(:workflows, [:status])

    create table(:workflow_nodes, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :workflow_id, references(:workflows, type: :binary_id, on_delete: :delete_all),
        null: false

      add :type, :string, null: false
      add :name, :string, null: false
      add :position_x, :float, null: false, default: 0.0
      add :position_y, :float, null: false, default: 0.0
      add :config, :map, default: %{}

      timestamps(type: :utc_datetime)
    end

    create index(:workflow_nodes, [:workflow_id])
    create index(:workflow_nodes, [:type])

    create table(:workflow_edges, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :workflow_id, references(:workflows, type: :binary_id, on_delete: :delete_all),
        null: false

      add :source_node_id, references(:workflow_nodes, type: :binary_id, on_delete: :delete_all),
        null: false

      add :target_node_id, references(:workflow_nodes, type: :binary_id, on_delete: :delete_all),
        null: false

      add :source_handle, :string
      add :target_handle, :string
      add :condition, :map, default: %{}
      add :label, :string

      timestamps(type: :utc_datetime)
    end

    create index(:workflow_edges, [:workflow_id])
    create index(:workflow_edges, [:source_node_id])
    create index(:workflow_edges, [:target_node_id])

    create table(:workflow_triggers, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :workflow_id, references(:workflows, type: :binary_id, on_delete: :delete_all),
        null: false

      add :type, :string, null: false
      add :config, :map, default: %{}
      add :webhook_token, :string
      add :enabled, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create index(:workflow_triggers, [:workflow_id])
    create unique_index(:workflow_triggers, [:webhook_token])
    create index(:workflow_triggers, [:type])
  end
end
