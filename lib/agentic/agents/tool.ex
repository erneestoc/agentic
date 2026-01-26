defmodule Agentic.Agents.Tool do
  use Ecto.Schema
  import Ecto.Changeset

  @tool_types ~w(function http workflow knowledge)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "agent_tools" do
    field :name, :string
    field :description, :string
    field :type, :string
    field :schema, :map, default: %{}
    field :config, :map, default: %{}
    field :enabled, :boolean, default: true

    belongs_to :agent, Agentic.Agents.Agent

    timestamps(type: :utc_datetime)
  end

  def changeset(tool, attrs) do
    tool
    |> cast(attrs, [:name, :description, :type, :schema, :config, :enabled, :agent_id])
    |> validate_required([:name, :type, :agent_id])
    |> validate_inclusion(:type, @tool_types)
    |> validate_json_schema()
    |> foreign_key_constraint(:agent_id)
    |> unique_constraint([:agent_id, :name])
  end

  defp validate_json_schema(changeset) do
    schema = get_field(changeset, :schema) || %{}

    # Basic validation that the schema has required fields for function tools
    if get_field(changeset, :type) == "function" do
      if Map.has_key?(schema, "parameters") || Map.has_key?(schema, :parameters) do
        changeset
      else
        add_error(changeset, :schema, "function tools must have a parameters definition")
      end
    else
      changeset
    end
  end

  @doc """
  Converts the tool to the format expected by LLM APIs.
  """
  def to_llm_format(%__MODULE__{} = tool) do
    %{
      type: "function",
      function: %{
        name: tool.name,
        description: tool.description,
        parameters: tool.schema["parameters"] || tool.schema[:parameters] || %{}
      }
    }
  end

  def tool_types, do: @tool_types
end
