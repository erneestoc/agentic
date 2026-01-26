defmodule Agentic.Knowledge.AgentKnowledgeSource do
  @moduledoc """
  Join schema for the many-to-many relationship between agents and knowledge sources.

  This association allows workflow authors to attach knowledge bases to their AI
  assistants. An agent can have multiple knowledge sources, and a knowledge source
  can be shared across multiple agents.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "agent_knowledge_sources" do
    belongs_to :agent, Agentic.Agents.Agent
    belongs_to :knowledge_source, Agentic.Knowledge.KnowledgeSource

    timestamps(type: :utc_datetime)
  end

  def changeset(struct, attrs) do
    struct
    |> cast(attrs, [:agent_id, :knowledge_source_id])
    |> validate_required([:agent_id, :knowledge_source_id])
    |> foreign_key_constraint(:agent_id)
    |> foreign_key_constraint(:knowledge_source_id)
    |> unique_constraint([:agent_id, :knowledge_source_id])
  end
end
