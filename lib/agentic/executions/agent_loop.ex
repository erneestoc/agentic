defmodule Agentic.Executions.AgentLoop do
  @moduledoc """
  ReAct-style agent execution loop.

  Implements the Reason-Act-Observe pattern where an LLM iteratively:
  1. REASON: Analyzes the current state and decides what to do
  2. ACT: Calls tools to gather information or take actions
  3. OBSERVE: Receives tool results and incorporates into context

  The loop continues until:
  - The LLM produces a final response (no tool calls)
  - Maximum iterations reached
  - Token cost cap exceeded
  - An unrecoverable error occurs

  ## Usage

      {:ok, result} = AgentLoop.run(agent, initial_messages, [
        max_iterations: 10,
        cost_cap_tokens: 100_000,
        tools: [%{name: "search", type: "http", config: %{...}}]
      ])

  ## Result Structure

      %{
        response: "Final response content",
        messages: [%{role: "user", ...}, %{role: "assistant", ...}, ...],
        token_usage: %{input_tokens: N, output_tokens: N, total_tokens: N},
        iterations: N,
        stop_reason: :complete | :max_iterations | :cost_cap | :error
      }
  """

  alias Agentic.Agents.{Agent, ToolRegistry}
  alias Agentic.Executions.TokenTracker
  alias Agentic.LLM
  alias Agentic.Credentials

  require Logger

  @default_max_iterations 10
  @default_tool_timeout 30_000

  @type stop_reason :: :complete | :max_iterations | :cost_cap | :error
  @type result :: %{
          response: String.t() | nil,
          messages: [map()],
          token_usage: map(),
          iterations: non_neg_integer(),
          stop_reason: stop_reason(),
          error: term() | nil
        }

  @doc """
  Runs the agent loop until completion or a limit is reached.

  ## Parameters
    - agent: The Agent struct with model configuration
    - messages: Initial conversation messages
    - opts: Options for controlling execution

  ## Options
    - :max_iterations - Maximum loop iterations (default: #{@default_max_iterations})
    - :cost_cap_tokens - Token limit to stop execution (default: nil, no limit)
    - :tools - List of tool configurations available to the agent
    - :tool_timeout - Timeout for each tool execution in ms (default: #{@default_tool_timeout})
    - :max_concurrency - Maximum parallel tool executions (default: 5)
    - :context - Additional context data available to tools
    - :on_iteration - Callback function called after each iteration

  ## Returns
    {:ok, result} on successful completion
    {:error, reason} on failure
  """
  @spec run(Agent.t(), [map()], keyword()) :: {:ok, result()} | {:error, term()}
  def run(%Agent{} = agent, messages, opts \\ []) when is_list(messages) do
    max_iterations = Keyword.get(opts, :max_iterations, @default_max_iterations)
    cost_cap = Keyword.get(opts, :cost_cap_tokens)
    tools = Keyword.get(opts, :tools, [])
    context = Keyword.get(opts, :context, %{})

    # Add tools to context for ToolRegistry
    context = Map.put(context, :tools, tools)

    # Preload credential if needed
    agent = ensure_credential_loaded(agent)

    # Format tools for LLM
    llm_tools = ToolRegistry.format_for_llm(tools)

    # Initialize token tracker
    tracker = TokenTracker.new()

    # Prepend system prompt if present
    messages =
      if agent.system_prompt do
        [%{role: "system", content: agent.system_prompt} | messages]
      else
        messages
      end

    Logger.info("Starting agent loop for #{agent.name} with #{length(tools)} tools")

    state = %{
      agent: agent,
      messages: messages,
      tracker: tracker,
      tools: tools,
      llm_tools: llm_tools,
      context: context,
      opts: opts,
      max_iterations: max_iterations,
      cost_cap: cost_cap,
      final_response: nil,
      stop_reason: nil,
      error: nil
    }

    do_loop(state)
  end

  @doc """
  Runs the agent loop with explicit configuration (no Agent struct).

  Useful for testing or when configuration is provided externally.

  ## Options
    Same as run/3, plus:
    - :provider - LLM provider ("openai_compatible" or "anthropic")
    - :model - Model name
    - :api_key - API key
    - :base_url - API base URL (optional)
    - :temperature - Temperature (default: 0.7)
    - :system_prompt - System prompt (optional)
  """
  @spec run_with_config(map(), [map()], keyword()) :: {:ok, result()} | {:error, term()}
  def run_with_config(config, messages, opts \\ []) when is_map(config) do
    # Build minimal agent struct from config
    agent = %Agent{
      id: config[:id] || Ecto.UUID.generate(),
      name: config[:name] || "inline-agent",
      model_provider: config[:provider] || "openai_compatible",
      model_name: config[:model] || "gpt-4o",
      temperature: config[:temperature] || 0.7,
      system_prompt: config[:system_prompt],
      settings: %{
        "api_key" => config[:api_key],
        "base_url" => config[:base_url]
      }
    }

    run(agent, messages, opts)
  end

  # Main loop implementation
  defp do_loop(state) do
    %{
      agent: agent,
      messages: messages,
      tracker: tracker,
      llm_tools: llm_tools,
      max_iterations: max_iterations,
      cost_cap: cost_cap,
      opts: opts
    } = state

    # Check iteration limit BEFORE making LLM call
    if TokenTracker.exceeds_iterations?(tracker, max_iterations) do
      Logger.info("Agent loop stopped: max iterations (#{max_iterations}) reached")
      finalize(state, :max_iterations)
    else
      # Check cost cap BEFORE making LLM call
      if TokenTracker.exceeds_cap?(tracker, cost_cap) do
        Logger.info("Agent loop stopped: cost cap (#{cost_cap} tokens) exceeded")
        finalize(state, :cost_cap)
      else
        # Make LLM call
        llm_opts =
          [temperature: agent.temperature]
          |> maybe_add_tools(llm_tools)
          |> maybe_add_max_tokens(agent.max_tokens)

        case call_llm(agent, messages, llm_opts, opts) do
          {:ok, response} ->
            # Track tokens and increment iteration
            tracker =
              tracker
              |> TokenTracker.add(response)
              |> TokenTracker.increment_iteration()

            state = %{state | tracker: tracker}

            # Call iteration callback if provided
            if callback = Keyword.get(opts, :on_iteration) do
              callback.(tracker.iterations, response, tracker)
            end

            # Process response
            process_response(state, response)

          {:error, reason} ->
            Logger.error("LLM call failed: #{inspect(reason)}")
            state = %{state | error: reason}
            finalize(state, :error)
        end
      end
    end
  end

  defp process_response(state, response) do
    tool_calls = response.tool_calls || []
    content = response.content

    if Enum.empty?(tool_calls) do
      # No tool calls - this is the final response
      Logger.info("Agent loop complete: final response received")
      state = %{state | final_response: content}

      # Add assistant message
      messages = state.messages ++ [%{role: "assistant", content: content}]
      state = %{state | messages: messages}

      finalize(state, :complete)
    else
      # Has tool calls - execute them and continue
      Logger.debug("Agent requesting #{length(tool_calls)} tool calls")

      # Add assistant message with tool calls
      assistant_msg = %{
        role: "assistant",
        content: content,
        tool_calls: tool_calls
      }

      messages = state.messages ++ [assistant_msg]

      # Execute tools in parallel
      tool_results = execute_tools(tool_calls, state)

      # Add tool results as messages
      tool_messages = format_tool_results(tool_results, state.agent.model_provider)
      messages = messages ++ tool_messages

      state = %{state | messages: messages}

      # Continue loop
      do_loop(state)
    end
  end

  defp execute_tools(tool_calls, state) do
    %{context: context, opts: opts} = state

    timeout = Keyword.get(opts, :tool_timeout, @default_tool_timeout)
    max_concurrency = Keyword.get(opts, :max_concurrency, 5)

    ToolRegistry.execute_tools(tool_calls, context,
      timeout: timeout,
      max_concurrency: max_concurrency
    )
  end

  defp format_tool_results(results, provider) do
    case provider do
      "anthropic" ->
        # Anthropic expects tool results in a specific format
        tool_results =
          Enum.map(results, fn {tool_call_id, result} ->
            %{
              tool_call_id: tool_call_id,
              result: format_result_content(result)
            }
          end)

        [%{role: "tool", tool_results: tool_results}]

      _ ->
        # OpenAI format - each tool result is a separate message
        Enum.map(results, fn {tool_call_id, result} ->
          %{
            role: "tool",
            tool_call_id: tool_call_id,
            content: format_result_content(result)
          }
        end)
    end
  end

  defp format_result_content({:ok, data}) when is_map(data) do
    case Jason.encode(data) do
      {:ok, json} -> json
      {:error, _} -> inspect(data)
    end
  end

  defp format_result_content({:ok, data}) when is_binary(data), do: data
  defp format_result_content({:ok, data}), do: inspect(data)

  defp format_result_content({:error, reason}) do
    error_msg = ToolRegistry.format_error_for_llm({:error, reason})
    "Error: #{error_msg}"
  end

  defp finalize(state, stop_reason) do
    %{
      messages: messages,
      tracker: tracker,
      final_response: response,
      error: error
    } = state

    result = %{
      response: response,
      messages: messages,
      token_usage: TokenTracker.summary(tracker),
      iterations: tracker.iterations,
      stop_reason: stop_reason,
      error: error
    }

    Logger.info(
      "Agent loop finished: #{stop_reason}, iterations: #{tracker.iterations}, " <>
        "tokens: #{tracker.total_tokens}"
    )

    {:ok, result}
  end

  defp call_llm(agent, messages, opts, state_opts) do
    # Build config from agent
    config = build_llm_config(agent)

    # Pass through adapter option if present (for testing)
    opts =
      case Keyword.get(state_opts, :adapter) do
        nil -> opts
        adapter -> Keyword.put(opts, :adapter, adapter)
      end

    LLM.chat_with_config(agent.model_provider, config, messages, opts)
  end

  defp build_llm_config(%Agent{credential: %Credentials.Credential{} = credential} = agent) do
    # Credential is preloaded
    case Credentials.get_config(credential) do
      {:ok, cred_config} ->
        %{
          api_key: cred_config["api_key"],
          base_url: cred_config["base_url"],
          model: agent.model_name
        }

      {:error, _} ->
        # Fallback to settings
        build_config_from_settings(agent)
    end
  end

  defp build_llm_config(%Agent{credential_id: nil} = agent) do
    build_config_from_settings(agent)
  end

  defp build_llm_config(%Agent{credential_id: credential_id} = agent)
       when not is_nil(credential_id) do
    credential = Credentials.get_credential!(credential_id)

    case Credentials.get_config(credential) do
      {:ok, config} ->
        %{
          api_key: config["api_key"],
          base_url: config["base_url"],
          model: agent.model_name
        }

      {:error, _} ->
        build_config_from_settings(agent)
    end
  end

  defp build_config_from_settings(agent) do
    %{
      api_key: agent.settings["api_key"],
      base_url: agent.settings["base_url"] || "http://localhost:1234/v1",
      model: agent.model_name
    }
  end

  defp ensure_credential_loaded(%Agent{credential_id: nil} = agent), do: agent

  defp ensure_credential_loaded(%Agent{credential: %Credentials.Credential{}} = agent),
    do: agent

  defp ensure_credential_loaded(%Agent{credential_id: credential_id} = agent)
       when not is_nil(credential_id) do
    credential = Credentials.get_credential!(credential_id)
    %{agent | credential: credential}
  end

  defp ensure_credential_loaded(agent), do: agent

  defp maybe_add_tools(opts, []), do: opts
  defp maybe_add_tools(opts, tools), do: Keyword.put(opts, :tools, tools)

  defp maybe_add_max_tokens(opts, nil), do: opts
  defp maybe_add_max_tokens(opts, max), do: Keyword.put(opts, :max_tokens, max)
end
