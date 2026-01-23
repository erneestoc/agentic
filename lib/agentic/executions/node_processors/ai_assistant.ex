defmodule Agentic.Executions.NodeProcessors.AIAssistant do
  @moduledoc """
  Processor for AI Assistant nodes.

  Uses a configured assistant (agent) to process messages and generate responses.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Agents
  alias Agentic.LLM

  @impl true
  def execute(node, context) do
    config = node.config

    # Get assistant_id from config (node_types.ex uses assistant_id)
    assistant_id = config["assistant_id"] || config[:assistant_id]
    additional_context = config["context"] || config[:context] || ""

    unless assistant_id do
      {:error, "No assistant configured for this node"}
    else
      execute_with_assistant(assistant_id, additional_context, context)
    end
  end

  defp execute_with_assistant(assistant_id, additional_context, context) do
    # Get the agent/assistant
    agent = Agents.get_agent_with_config!(assistant_id)

    # Build the message from context
    # The input comes from the "message" input handle or from context
    message_content = get_message_content(context)

    # Add additional context if provided
    full_message =
      if additional_context != "" do
        "#{additional_context}\n\n#{message_content}"
      else
        message_content
      end

    # Build messages
    messages = [%{role: "user", content: full_message}]

    # Get tools if configured
    tools = Agents.tools_for_llm(agent)

    case LLM.chat(agent, messages, tools: tools) do
      {:ok, response} ->
        {:ok, %{
          response: response.content,
          tool_calls: response.tool_calls,
          assistant_id: assistant_id
        }}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp get_message_content(context) do
    # Try to get message from various sources in context
    cond do
      # Direct message field
      is_binary(context["message"]) ->
        context["message"]

      # Input field (common for upstream data)
      is_binary(context["input"]) ->
        context["input"]

      # Text field (common for AI nodes)
      is_binary(context["text"]) ->
        context["text"]

      # Name field (for lead data etc)
      Map.has_key?(context, "name") ->
        # Format structured data as a message
        context
        |> Enum.filter(fn {k, _v} -> is_binary(k) end)
        |> Enum.map(fn {k, v} -> "#{k}: #{inspect(v)}" end)
        |> Enum.join("\n")

      # Fallback to JSON representation
      true ->
        Jason.encode!(context)
    end
  end
end
