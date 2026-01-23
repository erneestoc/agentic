defmodule Agentic.Workflows.TestCase do
  @moduledoc """
  Stores saved test cases for workflows.

  Test cases allow users to save named input data sets that can be reused
  for testing workflow execution. Optionally includes expected output for
  comparison against actual results.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "test_cases" do
    field :name, :string
    field :description, :string
    field :input_data, :map
    field :expected_output, :map

    belongs_to :workflow, Agentic.Workflows.Workflow

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(test_case, attrs) do
    test_case
    |> cast(attrs, [:name, :description, :input_data, :expected_output, :workflow_id])
    |> validate_required([:name, :input_data, :workflow_id])
    |> foreign_key_constraint(:workflow_id)
  end
end
