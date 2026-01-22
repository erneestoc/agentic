defmodule Agentic.Executions.NodeExecution do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(pending running completed failed skipped)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "workflow_node_executions" do
    field :status, :string, default: "pending"
    field :input, :map, default: %{}
    field :output, :map
    field :error, :string
    field :started_at, :utc_datetime
    field :completed_at, :utc_datetime

    belongs_to :execution, Agentic.Executions.WorkflowExecution
    belongs_to :node, Agentic.Workflows.Node

    timestamps(type: :utc_datetime)
  end

  def changeset(node_execution, attrs) do
    node_execution
    |> cast(attrs, [
      :status,
      :input,
      :output,
      :error,
      :started_at,
      :completed_at,
      :execution_id,
      :node_id
    ])
    |> validate_required([:execution_id])
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:execution_id)
    |> foreign_key_constraint(:node_id)
  end

  def statuses, do: @statuses
end
