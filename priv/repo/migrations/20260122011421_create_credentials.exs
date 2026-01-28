defmodule Agentic.Repo.Migrations.CreateCredentials do
  use Ecto.Migration

  def change do
    create table(:credentials, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :name, :string, null: false
      add :provider, :string, null: false
      add :config, :binary, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:credentials, [:organization_id])
    create unique_index(:credentials, [:organization_id, :name])
  end
end
