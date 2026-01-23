defmodule Agentic.Executions.NodeProcessors.Agent do
  @moduledoc """
  Node processor for autonomous AI agent execution.

  Executes an agent loop that can autonomously select and call tools
  based on conversation context. Supports configurable iteration limits,
  cost caps, and semantic memory search.

  ## Configuration Options

    * `credential_id` - Required. LLM provider credential.
    * `model` - Model name (default: "claude-sonnet-4-20250514").
    * `system_prompt` - System prompt for the agent.
    * `tools` - List of tool configurations (HTTP, MCP).
    * `max_iterations` - Maximum loop iterations (default: 10).
    * `cost_cap_tokens` - Token limit to halt execution.
    * `temperature` - LLM temperature (default: 0.7).
    * `session_scope` - Memory scope: "isolated", "persistent", or "workflow".
    * `embedding_credential_id` - Credential for embedding provider (for semantic search).
    * `include_history` - Whether to include relevant history (default: false).
    * `history_limit` - Max history messages to include (default: 5).

  ## Input Context

  Expects `input` or `message` in context for the initial user message.
  Can also accept `conversation_id` for persistent sessions.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Agents.Agent
  alias Agentic.Executions.AgentLoop
  alias Agentic.Conversations
  alias Agentic.Conversations.MemorySearch
  alias Agentic.Conversations.Message
  alias Agentic.Credentials
  alias Agentic.Repo

  require Logger

  @default_model "claude-sonnet-4-20250514"
  @default_max_iterations 10
  @default_temperature 0.7

  @impl true
  def execute(node, context) do
    config = node.config

    # Extract configuration
    credential_id = get_config(config, "credential_id")
    model = get_config(config, "model") || @default_model
    system_prompt = get_config(config, "system_prompt")
    tools = get_config(config, "tools") || []
    max_iterations = get_config(config, "max_iterations") || @default_max_iterations
    cost_cap_tokens = get_config(config, "cost_cap_tokens")
    temperature = get_config(config, "temperature") || @default_temperature
    session_scope = get_config(config, "session_scope") || "isolated"
    embedding_credential_id = get_config(config, "embedding_credential_id")
    include_history = get_config(config, "include_history") || false
    history_limit = get_config(config, "history_limit") || 5

    # Validate required config
    with {:ok, _} <- require_config(credential_id, "credential_id"),
         {:ok, agent} <- build_agent(credential_id, model, system_prompt, temperature) do
      # Get user input from context
      user_input = get_user_input(context)

      # Build initial messages
      initial_messages =
        build_initial_messages(
          user_input,
          context,
          session_scope,
          include_history,
          embedding_credential_id,
          history_limit
        )

      # Build agent loop options
      loop_opts = [
        max_iterations: max_iterations,
        cost_cap_tokens: cost_cap_tokens,
        tools: tools,
        context: context
      ]

      # Run agent loop
      case AgentLoop.run(agent, initial_messages, loop_opts) do
        {:ok, state} ->
          # Optionally persist conversation
          maybe_persist_conversation(state, config, context)

          # Build result
          {:ok, build_result(state)}

        {:error, reason} ->
          Logger.error("Agent execution failed: #{inspect(reason)}")
          {:error, reason}
      end
    end
  end

  # Private helpers

  defp get_config(config, key) do
    Map.get(config, key) || Map.get(config, String.to_atom(key))
  end

  defp require_config(nil, name), do: {:error, "#{name} is required"}
  defp require_config("", name), do: {:error, "#{name} is required"}
  defp require_config(value, _name), do: {:ok, value}

  defp build_agent(credential_id, model, system_prompt, temperature) do
    credential = Credentials.get_credential!(credential_id)

    agent = %Agent{
      id: Ecto.UUID.generate(),
      name: "workflow-agent",
      model_provider: credential.provider,
      model_name: model,
      temperature: temperature,
      system_prompt: system_prompt,
      credential_id: credential_id,
      credential: credential
    }

    {:ok, agent}
  rescue
    Ecto.NoResultsError ->
      {:error, "Credential not found: #{credential_id}"}
  end

  defp get_user_input(context) do
    context["input"] ||
      context[:input] ||
      context["message"] ||
      context[:message] ||
      ""
  end

  defp build_initial_messages(
         user_input,
         context,
         session_scope,
         include_history,
         embedding_cred,
         limit
       ) do
    # Start with current user message
    current_message = %{role: "user", content: user_input}

    # Load history based on session scope
    history =
      case session_scope do
        "isolated" ->
          []

        "persistent" ->
          # Load from user's conversation history
          load_persistent_history(context)

        "workflow" ->
          # Load from workflow execution context
          load_workflow_history(context)

        _ ->
          []
      end

    # Optionally add semantically relevant history
    relevant =
      if include_history && embedding_cred do
        search_relevant_history(user_input, context, embedding_cred, limit)
      else
        []
      end

    # Combine: history + relevant + current
    (history ++ relevant ++ [current_message])
    |> Enum.uniq_by(fn msg -> {msg[:role] || msg["role"], msg[:content] || msg["content"]} end)
  end

  defp load_persistent_history(context) do
    conversation_id = context["conversation_id"] || context[:conversation_id]

    if conversation_id do
      try do
        conversation = Conversations.get_conversation!(conversation_id)

        conversation
        |> Repo.preload(:messages)
        |> Map.get(:messages, [])
        |> Enum.sort_by(& &1.inserted_at, DateTime)
        |> Enum.take(-20)
        |> Enum.map(&Message.to_llm_format/1)
      rescue
        Ecto.NoResultsError -> []
      end
    else
      []
    end
  end

  defp load_workflow_history(context) do
    # Get messages from workflow context if stored there
    context["agent_messages"] || context[:agent_messages] || []
  end

  defp search_relevant_history(query, context, embedding_cred, limit) do
    org_id = context["organization_id"] || context[:organization_id]
    conversation_id = context["conversation_id"] || context[:conversation_id]

    opts = [
      credential_id: embedding_cred,
      organization_id: org_id,
      exclude_conversation_id: conversation_id,
      limit: limit
    ]

    case MemorySearch.search(query, opts) do
      {:ok, results} ->
        # Format search results as context messages
        if Enum.any?(results) do
          context_text =
            results
            |> Enum.map(fn r -> "- #{r.content}" end)
            |> Enum.join("\n")

          [
            %{
              role: "system",
              content: "Relevant context from previous conversations:\n#{context_text}"
            }
          ]
        else
          []
        end

      {:error, reason} ->
        Logger.warning("History search failed: #{inspect(reason)}")
        []
    end
  end

  defp maybe_persist_conversation(state, config, context) do
    session_scope = get_config(config, "session_scope") || "isolated"
    embedding_cred = get_config(config, "embedding_credential_id")

    if session_scope in ["persistent", "workflow"] do
      org_id = context["organization_id"] || context[:organization_id]
      conversation_id = context["conversation_id"] || context[:conversation_id]

      if org_id do
        persist_messages(state.messages, org_id, conversation_id, embedding_cred)
      end
    end
  end

  defp persist_messages(messages, org_id, conversation_id, embedding_cred) do
    # Get or create conversation
    conversation =
      if conversation_id do
        try do
          Conversations.get_conversation!(conversation_id)
        rescue
          Ecto.NoResultsError -> nil
        end
      else
        nil
      end

    conversation =
      conversation ||
        case Conversations.create_conversation(
               %Agentic.Accounts.Organization{id: org_id},
               %{
                 channel: "api",
                 status: "active"
               }
             ) do
          {:ok, conv} -> conv
          {:error, _} -> nil
        end

    if conversation do
      # Persist messages
      Enum.each(messages, fn msg ->
        attrs = %{
          role: msg[:role] || msg["role"],
          content: msg[:content] || msg["content"],
          tool_calls: msg[:tool_calls] || msg["tool_calls"] || [],
          tool_results: msg[:tool_results] || msg["tool_results"] || []
        }

        case Conversations.create_message(conversation, attrs) do
          {:ok, message} ->
            # Optionally embed the message
            if embedding_cred && attrs.role in ["user", "assistant"] do
              Task.start(fn ->
                MemorySearch.embed_message(message, credential_id: embedding_cred)
              end)
            end

          {:error, reason} ->
            Logger.warning("Failed to persist message: #{inspect(reason)}")
        end
      end)
    end
  end

  defp build_result(state) do
    %{
      response: state.response,
      status: state.stop_reason,
      iterations: state.iterations,
      tokens: %{
        input: state.token_usage.input_tokens,
        output: state.token_usage.output_tokens,
        total: state.token_usage.total_tokens
      },
      duration_ms: state.token_usage.duration_ms,
      messages: state.messages
    }
  end
end
