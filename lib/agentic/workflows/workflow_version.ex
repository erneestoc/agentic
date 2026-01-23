defmodule Agentic.Workflows.WorkflowVersion do
  @moduledoc """
  Stores snapshots of workflow versions for history and restore capability.

  Each version captures the full state of a workflow including all nodes and edges
  at a point in time. Used for version history UI and restore functionality.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "workflow_versions" do
    field :version_number, :integer
    field :snapshot, :map
    field :change_summary, :string
    field :created_by, :binary_id

    belongs_to :workflow, Agentic.Workflows.Workflow

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(version, attrs) do
    version
    |> cast(attrs, [:version_number, :snapshot, :change_summary, :created_by, :workflow_id])
    |> validate_required([:version_number, :snapshot, :workflow_id])
    |> foreign_key_constraint(:workflow_id)
    |> unique_constraint([:workflow_id, :version_number])
  end
end
