defmodule Agentic.Conversations.Message do
  use Ecto.Schema
  import Ecto.Changeset

  @roles ~w(user assistant system tool)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "conversation_messages" do
    field :role, :string
    field :content, :string
    field :tool_calls, {:array, :map}, default: []
    field :tool_results, {:array, :map}, default: []
    field :metadata, :map, default: %{}
    field :tokens_used, :integer

    belongs_to :conversation, Agentic.Conversations.Conversation

    timestamps(type: :utc_datetime)
  end

  def changeset(message, attrs) do
    message
    |> cast(attrs, [
      :role,
      :content,
      :tool_calls,
      :tool_results,
      :metadata,
      :tokens_used,
      :conversation_id
    ])
    |> validate_required([:role, :conversation_id])
    |> validate_inclusion(:role, @roles)
    |> validate_content_or_tool_calls()
    |> foreign_key_constraint(:conversation_id)
  end

  defp validate_content_or_tool_calls(changeset) do
    content = get_field(changeset, :content)
    tool_calls = get_field(changeset, :tool_calls) || []
    tool_results = get_field(changeset, :tool_results) || []

    if is_nil(content) && Enum.empty?(tool_calls) && Enum.empty?(tool_results) do
      add_error(changeset, :content, "must have content, tool_calls, or tool_results")
    else
      changeset
    end
  end

  @doc """
  Creates a user message struct.
  """
  def user(content, metadata \\ %{}) do
    %{role: "user", content: content, metadata: metadata}
  end

  @doc """
  Creates an assistant message struct.
  """
  def assistant(content, opts \\ []) do
    %{
      role: "assistant",
      content: content,
      tool_calls: Keyword.get(opts, :tool_calls, []),
      metadata: Keyword.get(opts, :metadata, %{})
    }
  end

  @doc """
  Creates a system message struct.
  """
  def system(content) do
    %{role: "system", content: content}
  end

  @doc """
  Creates a tool result message struct.
  """
  def tool_result(tool_call_id, result) do
    %{
      role: "tool",
      content: nil,
      tool_results: [%{tool_call_id: tool_call_id, result: result}]
    }
  end

  @doc """
  Converts messages to the format expected by LLM APIs.
  """
  def to_llm_format(messages) when is_list(messages) do
    Enum.map(messages, &to_llm_format/1)
  end

  def to_llm_format(%__MODULE__{} = message) do
    base = %{role: message.role}

    base =
      if message.content do
        Map.put(base, :content, message.content)
      else
        base
      end

    base =
      if Enum.any?(message.tool_calls) do
        Map.put(base, :tool_calls, message.tool_calls)
      else
        base
      end

    if message.role == "tool" && Enum.any?(message.tool_results) do
      # For tool results, we typically need to format them specifically
      result = List.first(message.tool_results)
      Map.merge(base, %{tool_call_id: result["tool_call_id"], content: Jason.encode!(result["result"])})
    else
      base
    end
  end

  def roles, do: @roles
end
