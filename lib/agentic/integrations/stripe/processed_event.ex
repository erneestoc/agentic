defmodule Agentic.Integrations.Stripe.ProcessedEvent do
  @moduledoc """
  Ecto schema for tracking processed Stripe webhook events.
  Provides idempotency — prevents duplicate event processing.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  schema "stripe_processed_events" do
    field :event_id, :string
    field :credential_id, :binary_id
    field :event_type, :string
    field :processed_at, :utc_datetime

    timestamps(type: :utc_datetime, updated_at: false)
  end

  def changeset(event, attrs) do
    event
    |> cast(attrs, [:event_id, :credential_id, :event_type, :processed_at])
    |> validate_required([:event_id, :credential_id, :event_type, :processed_at])
    |> unique_constraint(:event_id)
  end
end
