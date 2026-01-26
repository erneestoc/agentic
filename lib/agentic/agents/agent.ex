defmodule Agentic.Agents.Agent do
  use Ecto.Schema
  import Ecto.Changeset

  @model_providers ~w(openai_compatible anthropic)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "agents" do
    field :name, :string
    field :description, :string
    field :model_provider, :string
    field :model_name, :string
    field :temperature, :float, default: 0.7
    field :max_tokens, :integer
    field :system_prompt, :string
    field :settings, :map, default: %{}
    field :enabled, :boolean, default: true

    belongs_to :organization, Agentic.Accounts.Organization
    belongs_to :credential, Agentic.Credentials.Credential
    has_many :prompts, Agentic.Agents.Prompt, on_delete: :delete_all
    has_many :tools, Agentic.Agents.Tool, on_delete: :delete_all

    many_to_many :knowledge_sources, Agentic.Knowledge.KnowledgeSource,
      join_through: Agentic.Knowledge.AgentKnowledgeSource,
      on_replace: :delete

    timestamps(type: :utc_datetime)
  end

  def changeset(agent, attrs) do
    agent
    |> cast(attrs, [
      :name,
      :description,
      :model_provider,
      :model_name,
      :temperature,
      :max_tokens,
      :system_prompt,
      :settings,
      :enabled,
      :organization_id,
      :credential_id
    ])
    |> validate_required([:name, :model_provider, :model_name, :organization_id])
    |> validate_inclusion(:model_provider, @model_providers)
    |> validate_number(:temperature, greater_than_or_equal_to: 0.0, less_than_or_equal_to: 2.0)
    |> validate_number(:max_tokens, greater_than: 0)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:credential_id)
  end

  def model_providers, do: @model_providers
end
