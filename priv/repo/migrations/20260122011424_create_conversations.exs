defmodule Agentic.Repo.Migrations.CreateConversations do
  use Ecto.Migration

  def change do
    create table(:conversations, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :agent_id, references(:agents, type: :binary_id, on_delete: :nilify_all)
      add :channel, :string, null: false
      add :external_id, :string
      add :external_metadata, :map, default: %{}
      add :status, :string, null: false, default: "active"
      add :state, :map, default: %{}
      add :context, :map, default: %{}
      add :last_activity_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:conversations, [:organization_id])
    create index(:conversations, [:agent_id])
    create index(:conversations, [:channel])
    create index(:conversations, [:status])
    create index(:conversations, [:last_activity_at])
    create unique_index(:conversations, [:channel, :external_id])

    create table(:conversation_messages, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :conversation_id, references(:conversations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :role, :string, null: false
      add :content, :text
      add :tool_calls, {:array, :map}, default: []
      add :tool_results, {:array, :map}, default: []
      add :metadata, :map, default: %{}
      add :tokens_used, :integer

      timestamps(type: :utc_datetime)
    end

    create index(:conversation_messages, [:conversation_id])
    create index(:conversation_messages, [:role])
    create index(:conversation_messages, [:inserted_at])
  end
end
