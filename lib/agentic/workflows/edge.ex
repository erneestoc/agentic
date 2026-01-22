defmodule Agentic.Workflows.Edge do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "workflow_edges" do
    field :source_handle, :string
    field :target_handle, :string
    field :condition, :map, default: %{}
    field :label, :string

    belongs_to :workflow, Agentic.Workflows.Workflow
    belongs_to :source_node, Agentic.Workflows.Node
    belongs_to :target_node, Agentic.Workflows.Node

    timestamps(type: :utc_datetime)
  end

  def changeset(edge, attrs) do
    edge
    |> cast(attrs, [
      :source_handle,
      :target_handle,
      :condition,
      :label,
      :workflow_id,
      :source_node_id,
      :target_node_id
    ])
    |> validate_required([:workflow_id, :source_node_id, :target_node_id])
    |> foreign_key_constraint(:workflow_id)
    |> foreign_key_constraint(:source_node_id)
    |> foreign_key_constraint(:target_node_id)
  end
end
