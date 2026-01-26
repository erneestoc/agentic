defmodule Agentic.Executions.NodeProcessors.AIAssistant do
  @moduledoc """
  Processor for AI Assistant nodes.

  Uses a configured assistant (agent) to process messages and generate responses.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Agents
  alias Agentic.Agents.Tool
  alias Agentic.Knowledge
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
    agent = Agents.get_agent_with_config!(assistant_id)
    message_content = get_message_content(context)

    full_message =
      if additional_context != "" do
        "#{additional_context}\n\n#{message_content}"
      else
        message_content
      end

    messages = [%{role: "user", content: full_message}]

    # Get existing enabled tools
    existing_tools = agent.tools |> Enum.filter(& &1.enabled)

    # Check for attached knowledge sources
    knowledge_source_ids = Knowledge.list_agent_knowledge_source_ids(agent)

    if Enum.empty?(knowledge_source_ids) do
      # No knowledge sources -- use existing simple path
      tools = Agents.tools_for_llm(agent)

      case LLM.chat(agent, messages, tools: tools) do
        {:ok, response} ->
          {:ok,
           %{
             response: response.content,
             tool_calls: response.tool_calls,
             assistant_id: assistant_id
           }}

        {:error, reason} ->
          {:error, reason}
      end
    else
      # Has knowledge sources -- build knowledge tool and use AgentLoop
      embedding_credential_id = get_embedding_credential_id(agent)

      knowledge_tool = %{
        name: "search_knowledge",
        description:
          "Search the attached knowledge bases for relevant information. Use this when you need to find specific facts, procedures, or details from the knowledge base documents.",
        type: "knowledge",
        enabled: true,
        config: %{
          "knowledge_source_ids" => knowledge_source_ids,
          "embedding_credential_id" => embedding_credential_id
        },
        schema: %{
          "parameters" => %{
            "type" => "object",
            "properties" => %{
              "query" => %{
                "type" => "string",
                "description" => "The search query - be specific and include key terms"
              }
            },
            "required" => ["query"]
          }
        }
      }

      all_tools = Enum.map(existing_tools, &tool_to_map/1) ++ [knowledge_tool]

      case Agentic.Executions.AgentLoop.run(agent, messages, tools: all_tools, max_iterations: 5) do
        {:ok, result} ->
          {:ok,
           %{
             response: result.response,
             tool_calls: nil,
             assistant_id: assistant_id,
             iterations: result.iterations,
             token_usage: result.token_usage,
             knowledge_searches: extract_knowledge_searches(result.messages)
           }}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  # Convert a Tool struct to a map for AgentLoop compatibility
  defp tool_to_map(%Tool{} = tool) do
    %{
      name: tool.name,
      description: tool.description,
      type: tool.type,
      enabled: tool.enabled,
      config: tool.config,
      schema: tool.schema
    }
  end

  # Get embedding credential from agent settings or fall back to the agent's LLM credential
  defp get_embedding_credential_id(agent) do
    case agent.settings do
      %{"embedding_credential_id" => id} when is_binary(id) and id != "" -> id
      _ -> agent.credential_id
    end
  end

  # Extract knowledge search events from messages for execution logging
  defp extract_knowledge_searches(messages) do
    messages
    |> Enum.filter(fn msg ->
      case msg do
        %{role: "assistant", tool_calls: calls} when is_list(calls) ->
          Enum.any?(calls, fn tc ->
            get_in(tc, ["function", "name"]) == "search_knowledge" ||
              get_in(tc, [:function, :name]) == "search_knowledge"
          end)

        _ ->
          false
      end
    end)
    |> Enum.flat_map(fn msg ->
      msg.tool_calls
      |> Enum.filter(fn tc ->
        get_in(tc, ["function", "name"]) == "search_knowledge" ||
          get_in(tc, [:function, :name]) == "search_knowledge"
      end)
      |> Enum.map(fn tc ->
        args_raw =
          get_in(tc, ["function", "arguments"]) || get_in(tc, [:function, :arguments]) || "{}"

        args = if is_binary(args_raw), do: Jason.decode!(args_raw), else: args_raw
        %{query: args["query"]}
      end)
    end)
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
