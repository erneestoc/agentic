defmodule Agentic.Agents.Prompt do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "agent_prompts" do
    field :name, :string
    field :content, :string
    field :version, :integer, default: 1
    field :is_active, :boolean, default: true
    field :variables, {:array, :string}, default: []

    belongs_to :agent, Agentic.Agents.Agent

    timestamps(type: :utc_datetime)
  end

  def changeset(prompt, attrs) do
    prompt
    |> cast(attrs, [:name, :content, :version, :is_active, :variables, :agent_id])
    |> validate_required([:name, :content, :agent_id])
    |> extract_variables()
    |> foreign_key_constraint(:agent_id)
  end

  # Extracts variables from prompt content.
  # Variables are denoted by {{variable_name}} syntax.
  defp extract_variables(changeset) do
    content = get_field(changeset, :content) || ""

    variables =
      ~r/\{\{(\w+)\}\}/
      |> Regex.scan(content)
      |> Enum.map(fn [_, var] -> var end)
      |> Enum.uniq()

    put_change(changeset, :variables, variables)
  end

  @doc """
  Renders the prompt content with the given variables.
  """
  def render(%__MODULE__{content: content}, variables) when is_map(variables) do
    Enum.reduce(variables, content, fn {key, value}, acc ->
      String.replace(acc, "{{#{key}}}", to_string(value))
    end)
  end
end
