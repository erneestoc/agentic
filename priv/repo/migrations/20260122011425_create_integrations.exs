defmodule Agentic.Repo.Migrations.CreateIntegrations do
  use Ecto.Migration

  def change do
    create table(:integrations, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :credential_id, references(:credentials, type: :binary_id, on_delete: :nilify_all)
      add :type, :string, null: false
      add :name, :string, null: false
      add :config, :map, default: %{}
      add :status, :string, null: false, default: "inactive"
      add :webhook_token, :string
      add :last_synced_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:integrations, [:organization_id])
    create index(:integrations, [:type])
    create unique_index(:integrations, [:webhook_token])

    create table(:email_inboxes, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :integration_id, references(:integrations, type: :binary_id, on_delete: :delete_all),
        null: false

      add :email_address, :string, null: false
      add :imap_host, :string
      add :imap_port, :integer
      add :imap_username, :string
      add :imap_password_encrypted, :binary
      add :last_uid, :integer
      add :polling_enabled, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create index(:email_inboxes, [:integration_id])
    create unique_index(:email_inboxes, [:email_address])
  end
end
