defmodule Agentic.Repo.Migrations.CreateStripeProcessedEvents do
  use Ecto.Migration

  def change do
    create table(:stripe_processed_events, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :event_id, :string, null: false
      add :credential_id, :binary_id, null: false
      add :event_type, :string, null: false
      add :processed_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create unique_index(:stripe_processed_events, [:event_id])
    create index(:stripe_processed_events, [:credential_id])
    create index(:stripe_processed_events, [:inserted_at])
  end
end
