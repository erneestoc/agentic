defmodule Agentic.Workflows.Node do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "workflow_nodes" do
    field :type, :string
    field :name, :string
    field :position_x, :float, default: 0.0
    field :position_y, :float, default: 0.0
    field :config, :map, default: %{}

    belongs_to :workflow, Agentic.Workflows.Workflow

    timestamps(type: :utc_datetime)
  end

  def changeset(node, attrs) do
    node
    |> cast(attrs, [:type, :name, :position_x, :position_y, :config, :workflow_id])
    |> validate_required([:type, :name, :workflow_id])
    |> validate_node_type()
    |> foreign_key_constraint(:workflow_id)
  end

  defp validate_node_type(changeset) do
    type = get_field(changeset, :type)

    if type && !Agentic.Workflows.NodeTypes.valid_type?(type) do
      add_error(changeset, :type, "is not a valid node type")
    else
      changeset
    end
  end
end
