# Skill: Create Ecto Migration

## When to Use
When the user asks to create a database table, add a column, create an index, or make any database schema change.

## Instructions

1. Generate the migration file using mix:
```bash
mix ecto.gen.migration <migration_name>
```

2. Edit the generated migration file following these conventions:
   - Use `binary_id` for primary keys and foreign keys
   - Use `timestamps(type: :utc_datetime)`
   - Add appropriate indexes for foreign keys and frequently queried columns
   - Use `Ecto.Enum` compatible column types (`:string` with check constraints or just `:string`)
   - Make migrations reversible when possible

3. Example migration structure:
```elixir
defmodule Agentic.Repo.Migrations.CreateWorkflows do
  use Ecto.Migration

  def change do
    create table(:workflows, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :description, :text
      add :status, :string, default: "draft", null: false
      add :version, :integer, default: 1, null: false
      add :metadata, :map, default: %{}
      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:workflows, [:organization_id])
    create index(:workflows, [:status])
  end
end
```

4. For JSONB columns that need querying, add GIN indexes:
```elixir
create index(:table_name, [:jsonb_column], using: :gin)
```

5. Run the migration:
```bash
mix ecto.migrate
```

## Common Column Types
- `:binary_id` - UUIDs
- `:string` - Short text (varchar 255)
- `:text` - Long text
- `:integer` / `:bigint` - Numbers
- `:float` / `:decimal` - Decimals
- `:boolean` - True/false
- `:map` / `:jsonb` - JSON data (use `:map` in migration, Ecto handles as JSONB)
- `:utc_datetime` - Timestamps
- `{:array, :string}` - Arrays
