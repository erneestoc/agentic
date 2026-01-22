defmodule Agentic.Workflows.Workflow do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(draft active paused archived)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "workflows" do
    field :name, :string
    field :description, :string
    field :status, :string, default: "draft"
    field :version, :integer, default: 1
    field :settings, :map, default: %{}

    belongs_to :organization, Agentic.Accounts.Organization
    has_many :nodes, Agentic.Workflows.Node, on_delete: :delete_all
    has_many :edges, Agentic.Workflows.Edge, on_delete: :delete_all
    has_many :triggers, Agentic.Workflows.Trigger, on_delete: :delete_all

    timestamps(type: :utc_datetime)
  end

  def changeset(workflow, attrs) do
    workflow
    |> cast(attrs, [:name, :description, :status, :version, :settings, :organization_id])
    |> validate_required([:name, :organization_id])
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:organization_id)
  end

  def statuses, do: @statuses
end
