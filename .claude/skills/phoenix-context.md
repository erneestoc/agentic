# Skill: Create Phoenix Context

## When to Use
When the user asks to create a new domain module, business logic layer, or mentions needing CRUD operations for a resource.

## Instructions

1. Create the context module at `lib/agentic/<context_name>.ex`
2. Create schema modules at `lib/agentic/<context_name>/<schema>.ex`

### Context Module Template

```elixir
defmodule Agentic.ContextName do
  @moduledoc """
  The ContextName context handles [describe domain].
  """

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.ContextName.Schema

  ## Schema Functions

  @doc """
  Returns the list of schemas for the given scope.
  """
  def list_schemas(organization) do
    Schema
    |> where(organization_id: ^organization.id)
    |> order_by(desc: :inserted_at)
    |> Repo.all()
  end

  @doc """
  Gets a single schema.
  Raises `Ecto.NoResultsError` if not found.
  """
  def get_schema!(id), do: Repo.get!(Schema, id)

  @doc """
  Gets a single schema, returns nil if not found.
  """
  def get_schema(id), do: Repo.get(Schema, id)

  @doc """
  Creates a schema.
  """
  def create_schema(organization, attrs \\ %{}) do
    %Schema{organization_id: organization.id}
    |> Schema.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a schema.
  """
  def update_schema(%Schema{} = schema, attrs) do
    schema
    |> Schema.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a schema.
  """
  def delete_schema(%Schema{} = schema) do
    Repo.delete(schema)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking schema changes.
  """
  def change_schema(%Schema{} = schema, attrs \\ %{}) do
    Schema.changeset(schema, attrs)
  end
end
```

### Schema Module Template

```elixir
defmodule Agentic.ContextName.Schema do
  @moduledoc """
  Schema for [describe what this represents].
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "table_name" do
    field :name, :string
    field :status, Ecto.Enum, values: [:draft, :active, :archived], default: :draft
    field :config, :map, default: %{}

    belongs_to :organization, Agentic.Accounts.Organization
    has_many :related_items, Agentic.ContextName.RelatedItem

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(schema, attrs) do
    schema
    |> cast(attrs, [:name, :status, :config])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 255)
    |> foreign_key_constraint(:organization_id)
  end
end
```

## Key Conventions

1. **Always use binary_id** for primary and foreign keys
2. **Scope queries** by organization_id for multi-tenancy
3. **Use Ecto.Enum** for status/type fields
4. **Preload associations** explicitly, never use `Repo.preload` in schemas
5. **Keep changesets in schema modules**, complex validations in context
6. **Return tuples** `{:ok, result}` or `{:error, changeset}` from mutations
7. **Use `!` functions** only when error should crash (e.g., `get_schema!`)
