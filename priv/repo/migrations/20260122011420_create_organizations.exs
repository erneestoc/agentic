defmodule Agentic.Repo.Migrations.CreateOrganizations do
  use Ecto.Migration

  def change do
    create table(:organizations, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :slug, :string, null: false
      add :settings, :map, default: %{}

      timestamps(type: :utc_datetime)
    end

    create unique_index(:organizations, [:slug])

    create table(:organization_memberships, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :role, :string, null: false, default: "member"

      timestamps(type: :utc_datetime)
    end

    create index(:organization_memberships, [:organization_id])
    create index(:organization_memberships, [:user_id])
    create unique_index(:organization_memberships, [:organization_id, :user_id])

    # Add current_organization_id to users
    alter table(:users) do
      add :current_organization_id,
          references(:organizations, type: :binary_id, on_delete: :nilify_all)
    end
  end
end
