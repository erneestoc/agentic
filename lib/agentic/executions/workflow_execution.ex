defmodule Agentic.Executions.WorkflowExecution do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(pending running completed failed cancelled)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "workflow_executions" do
    field :status, :string, default: "pending"
    field :trigger_data, :map, default: %{}
    field :context, :map, default: %{}
    field :result, :map
    field :error, :string
    field :started_at, :utc_datetime
    field :completed_at, :utc_datetime

    belongs_to :workflow, Agentic.Workflows.Workflow
    belongs_to :organization, Agentic.Accounts.Organization
    belongs_to :trigger, Agentic.Workflows.Trigger
    has_many :node_executions, Agentic.Executions.NodeExecution, foreign_key: :execution_id

    timestamps(type: :utc_datetime)
  end

  def changeset(execution, attrs) do
    execution
    |> cast(attrs, [
      :status,
      :trigger_data,
      :context,
      :result,
      :error,
      :started_at,
      :completed_at,
      :workflow_id,
      :organization_id,
      :trigger_id
    ])
    |> validate_required([:organization_id])
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:workflow_id)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:trigger_id)
  end

  def statuses, do: @statuses
end
