defmodule Agentic.Conversations.Conversation do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(active waiting_input paused completed abandoned)
  @channels ~w(whatsapp web api email nl_builder)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "conversations" do
    field :channel, :string
    field :external_id, :string
    field :external_metadata, :map, default: %{}
    field :status, :string, default: "active"
    field :state, :map, default: %{}
    field :context, :map, default: %{}
    field :last_activity_at, :utc_datetime

    belongs_to :organization, Agentic.Accounts.Organization
    belongs_to :agent, Agentic.Agents.Agent
    has_many :messages, Agentic.Conversations.Message, on_delete: :delete_all

    timestamps(type: :utc_datetime)
  end

  def changeset(conversation, attrs) do
    conversation
    |> cast(attrs, [
      :channel,
      :external_id,
      :external_metadata,
      :status,
      :state,
      :context,
      :last_activity_at,
      :organization_id,
      :agent_id
    ])
    |> validate_required([:channel, :organization_id])
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:channel, @channels)
    |> unique_constraint([:channel, :external_id])
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:agent_id)
  end

  def statuses, do: @statuses
  def channels, do: @channels
end
