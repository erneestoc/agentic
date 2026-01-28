defmodule Agentic.Repo.Migrations.CreateExecutions do
  use Ecto.Migration

  def change do
    create table(:workflow_executions, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :workflow_id, references(:workflows, type: :binary_id, on_delete: :nilify_all)

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :trigger_id, references(:workflow_triggers, type: :binary_id, on_delete: :nilify_all)
      add :status, :string, null: false, default: "pending"
      add :trigger_data, :map, default: %{}
      add :context, :map, default: %{}
      add :result, :map
      add :error, :text
      add :started_at, :utc_datetime
      add :completed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:workflow_executions, [:workflow_id])
    create index(:workflow_executions, [:organization_id])
    create index(:workflow_executions, [:status])
    create index(:workflow_executions, [:inserted_at])

    create table(:workflow_node_executions, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :execution_id,
          references(:workflow_executions, type: :binary_id, on_delete: :delete_all),
          null: false

      add :node_id, references(:workflow_nodes, type: :binary_id, on_delete: :nilify_all)
      add :status, :string, null: false, default: "pending"
      add :input, :map, default: %{}
      add :output, :map
      add :error, :text
      add :started_at, :utc_datetime
      add :completed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:workflow_node_executions, [:execution_id])
    create index(:workflow_node_executions, [:node_id])
    create index(:workflow_node_executions, [:status])
  end
end
