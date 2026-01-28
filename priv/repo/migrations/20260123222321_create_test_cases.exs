defmodule Agentic.Repo.Migrations.CreateTestCases do
  use Ecto.Migration

  def change do
    create table(:test_cases, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :workflow_id, references(:workflows, type: :binary_id, on_delete: :delete_all),
        null: false

      add :name, :string, null: false
      add :description, :text
      add :input_data, :map, null: false
      add :expected_output, :map

      timestamps(type: :utc_datetime)
    end

    create index(:test_cases, [:workflow_id])
  end
end
