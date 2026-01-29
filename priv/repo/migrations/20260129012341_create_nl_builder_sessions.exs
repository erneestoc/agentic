defmodule Agentic.Repo.Migrations.CreateNlBuilderSessions do
  use Ecto.Migration

  def change do
    create table(:nl_builder_sessions, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :status, :string, null: false, default: "active"
      add :context, :map, null: false, default: %{}

      add :organization_id, references(:organizations, on_delete: :delete_all, type: :binary_id),
        null: false

      add :conversation_id, references(:conversations, on_delete: :nilify_all, type: :binary_id)
      add :workflow_id, references(:workflows, on_delete: :nilify_all, type: :binary_id)
      add :user_id, references(:users, on_delete: :nilify_all, type: :binary_id)

      timestamps(type: :utc_datetime)
    end

    create index(:nl_builder_sessions, [:organization_id])
    create index(:nl_builder_sessions, [:conversation_id])
    create index(:nl_builder_sessions, [:workflow_id])
    create index(:nl_builder_sessions, [:user_id])
    create index(:nl_builder_sessions, [:status])
  end
end
