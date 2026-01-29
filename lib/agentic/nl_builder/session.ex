defmodule Agentic.NLBuilder.Session do
  @moduledoc """
  Schema for NL Builder sessions.

  A session tracks the state of a natural language workflow building conversation,
  linking it to the eventual workflow after generation.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(active completed abandoned)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "nl_builder_sessions" do
    field :status, :string, default: "active"
    field :context, :map, default: %{}

    belongs_to :organization, Agentic.Accounts.Organization
    belongs_to :conversation, Agentic.Conversations.Conversation
    belongs_to :workflow, Agentic.Workflows.Workflow
    belongs_to :user, Agentic.Accounts.User

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(session, attrs) do
    session
    |> cast(attrs, [:status, :context, :conversation_id, :workflow_id, :user_id])
    |> validate_required([:organization_id])
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:conversation_id)
    |> foreign_key_constraint(:workflow_id)
    |> foreign_key_constraint(:user_id)
  end

  def statuses, do: @statuses
end
