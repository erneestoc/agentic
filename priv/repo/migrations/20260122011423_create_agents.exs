defmodule Agentic.Repo.Migrations.CreateAgents do
  use Ecto.Migration

  def change do
    create table(:agents, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :credential_id, references(:credentials, type: :binary_id, on_delete: :nilify_all)
      add :name, :string, null: false
      add :description, :text
      add :model_provider, :string, null: false
      add :model_name, :string, null: false
      add :temperature, :float, default: 0.7
      add :max_tokens, :integer
      add :system_prompt, :text
      add :settings, :map, default: %{}
      add :enabled, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create index(:agents, [:organization_id])
    create index(:agents, [:credential_id])

    create table(:agent_prompts, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :agent_id, references(:agents, type: :binary_id, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :content, :text, null: false
      add :version, :integer, null: false, default: 1
      add :is_active, :boolean, null: false, default: true
      add :variables, {:array, :string}, default: []

      timestamps(type: :utc_datetime)
    end

    create index(:agent_prompts, [:agent_id])
    create index(:agent_prompts, [:is_active])

    create table(:agent_tools, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :agent_id, references(:agents, type: :binary_id, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :description, :text
      add :type, :string, null: false
      add :schema, :map, default: %{}
      add :config, :map, default: %{}
      add :enabled, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create index(:agent_tools, [:agent_id])
    create unique_index(:agent_tools, [:agent_id, :name])
  end
end
