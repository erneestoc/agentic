defmodule Agentic.Repo.Migrations.CreateWorkflowVersions do
  use Ecto.Migration

  def change do
    create table(:workflow_versions, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :workflow_id, references(:workflows, type: :binary_id, on_delete: :delete_all),
        null: false

      add :version_number, :integer, null: false
      add :snapshot, :map, null: false
      add :change_summary, :text
      add :created_by, :binary_id

      timestamps(type: :utc_datetime)
    end

    create unique_index(:workflow_versions, [:workflow_id, :version_number])
    create index(:workflow_versions, [:workflow_id])
  end
end
