defmodule Agentic.Agents.ToolRegistry do
  @moduledoc """
  Manages tool configurations and parallel execution dispatch for agents.

  Supports HTTP and MCP tool types with validation, LLM formatting,
  and concurrent execution via Task.async_stream.
  """

  alias Agentic.Agents.Tool
  alias Agentic.MCP

  require Logger

  @tool_types ~w(http mcp function workflow knowledge stripe nl_builder)

  @doc """
  Validates a list of tool configurations.

  Returns {:ok, tools} if all valid, {:error, errors} with validation errors.

  ## Examples

      iex> ToolRegistry.validate_tools([%{name: "search", type: "http", config: %{url: "..."}}])
      {:ok, [%{name: "search", type: "http", ...}]}

      iex> ToolRegistry.validate_tools([%{name: "bad", type: "invalid"}])
      {:error, [%{tool: "bad", errors: ["invalid tool type: invalid"]}]}
  """
  @spec validate_tools([map()]) :: {:ok, [map()]} | {:error, [map()]}
  def validate_tools(tools) when is_list(tools) do
    results =
      tools
      |> Enum.map(&validate_tool/1)
      |> Enum.with_index()

    errors =
      results
      |> Enum.filter(fn {{status, _}, _} -> status == :error end)
      |> Enum.map(fn {{:error, errors}, idx} ->
        tool = Enum.at(tools, idx)
        %{tool: tool[:name] || tool["name"] || "tool_#{idx}", errors: errors}
      end)

    if Enum.empty?(errors) do
      {:ok, tools}
    else
      {:error, errors}
    end
  end

  def validate_tools(_), do: {:error, [%{tool: "root", errors: ["tools must be a list"]}]}

  @doc """
  Validates a single tool configuration.
  """
  @spec validate_tool(map()) :: {:ok, map()} | {:error, [String.t()]}
  def validate_tool(tool) when is_map(tool) do
    errors = []

    # Check required fields
    name = tool[:name] || tool["name"]
    type = tool[:type] || tool["type"]

    errors =
      if is_nil(name) or name == "" do
        ["name is required" | errors]
      else
        errors
      end

    errors =
      if is_nil(type) do
        ["type is required" | errors]
      else
        if type in @tool_types do
          errors
        else
          ["invalid tool type: #{type}" | errors]
        end
      end

    # Type-specific validation
    errors = errors ++ validate_tool_type(type, tool)

    if Enum.empty?(errors) do
      {:ok, tool}
    else
      {:error, Enum.reverse(errors)}
    end
  end

  def validate_tool(_), do: {:error, ["tool must be a map"]}

  defp validate_tool_type("http", tool) do
    config = tool[:config] || tool["config"] || %{}
    url = config[:url] || config["url"]

    if is_nil(url) or url == "" do
      ["http tool requires config.url"]
    else
      []
    end
  end

  defp validate_tool_type("mcp", tool) do
    config = tool[:config] || tool["config"] || %{}
    server_id = config[:server_id] || config["server_id"]
    tool_name = config[:tool_name] || config["tool_name"]

    errors = []

    errors =
      if is_nil(server_id) or server_id == "" do
        ["mcp tool requires config.server_id" | errors]
      else
        errors
      end

    errors =
      if is_nil(tool_name) or tool_name == "" do
        ["mcp tool requires config.tool_name" | errors]
      else
        errors
      end

    errors
  end

  defp validate_tool_type("function", _tool), do: []
  defp validate_tool_type("workflow", _tool), do: []
  defp validate_tool_type("knowledge", _tool), do: []
  defp validate_tool_type("stripe", _tool), do: []
  defp validate_tool_type(nil, _tool), do: []
  defp validate_tool_type(_, _tool), do: []

  @doc """
  Formats tools for LLM API consumption (OpenAI function calling format).

  ## Examples

      iex> ToolRegistry.format_for_llm([%Tool{name: "search", description: "Search", schema: %{...}}])
      [%{type: "function", function: %{name: "search", description: "Search", parameters: %{...}}}]
  """
  @spec format_for_llm([Tool.t() | map()]) :: [map()]
  def format_for_llm(tools) when is_list(tools) do
    Enum.map(tools, &tool_to_llm_format/1)
  end

  defp tool_to_llm_format(%Tool{} = tool) do
    Tool.to_llm_format(tool)
  end

  defp tool_to_llm_format(tool) when is_map(tool) do
    name = tool[:name] || tool["name"]
    description = tool[:description] || tool["description"]
    schema = tool[:schema] || tool["schema"] || %{}
    parameters = schema[:parameters] || schema["parameters"] || %{}

    %{
      type: "function",
      function: %{
        name: name,
        description: description,
        parameters: parameters
      }
    }
  end

  @doc """
  Executes multiple tools in parallel with configurable concurrency.

  ## Options
    * `:max_concurrency` - Maximum parallel executions (default: 5)
    * `:timeout` - Timeout per tool execution in ms (default: 30_000)
    * `:on_timeout` - How to handle timeouts: :kill_task (default) | :ignore

  ## Returns
    List of {tool_call_id, result} tuples where result is {:ok, data} or {:error, reason}
  """
  @spec execute_tools([map()], map(), keyword()) :: [
          {String.t(), {:ok, map()} | {:error, term()}}
        ]
  def execute_tools(tool_calls, context, opts \\ []) do
    max_concurrency = Keyword.get(opts, :max_concurrency, 5)
    timeout = Keyword.get(opts, :timeout, 30_000)
    on_timeout = Keyword.get(opts, :on_timeout, :kill_task)

    tool_calls
    |> Task.async_stream(
      fn tool_call -> execute_single_tool(tool_call, context, timeout) end,
      max_concurrency: max_concurrency,
      timeout: timeout,
      on_timeout: on_timeout
    )
    |> Enum.zip(tool_calls)
    |> Enum.map(fn {result, tool_call} ->
      tool_call_id = tool_call["id"] || tool_call[:id] || generate_id()
      {tool_call_id, unwrap_async_result(result, tool_call)}
    end)
  end

  @doc """
  Executes a single tool call and returns the result.

  Dispatches to the appropriate executor based on tool type.
  """
  @spec execute_tool(map(), map(), keyword()) :: {:ok, map()} | {:error, term()}
  def execute_tool(tool_call, context, opts \\ []) do
    timeout = Keyword.get(opts, :timeout, 30_000)
    execute_single_tool(tool_call, context, timeout)
  end

  defp execute_single_tool(tool_call, context, timeout) do
    function = tool_call["function"] || tool_call[:function] || %{}
    name = function["name"] || function[:name]
    arguments_raw = function["arguments"] || function[:arguments] || "{}"

    # Parse arguments
    arguments =
      case arguments_raw do
        args when is_binary(args) ->
          case Jason.decode(args) do
            {:ok, decoded} -> decoded
            {:error, _} -> %{"raw" => args}
          end

        args when is_map(args) ->
          args

        _ ->
          %{}
      end

    # Determine tool type from context or config
    tool_config = find_tool_config(name, context)
    tool_type = tool_config[:type] || tool_config["type"] || infer_tool_type(name, context)

    Logger.debug("Executing tool #{name} (type: #{tool_type}) with args: #{inspect(arguments)}")

    result =
      case tool_type do
        "http" -> execute_http_tool(tool_config, arguments, context, timeout)
        "mcp" -> execute_mcp_tool(tool_config, arguments, timeout)
        "function" -> execute_function_tool(tool_config, arguments, context)
        "workflow" -> execute_workflow_tool(tool_config, arguments, context)
        "knowledge" -> execute_knowledge_tool(tool_config, arguments, context)
        "stripe" -> execute_stripe_tool(tool_config, arguments, context)
        "nl_builder" -> execute_nl_builder_tool(tool_config, arguments)
        _ -> {:error, "Unknown tool type: #{tool_type}"}
      end

    case result do
      {:ok, data} ->
        Logger.debug("Tool #{name} succeeded: #{inspect(data)}")
        {:ok, data}

      {:error, reason} ->
        Logger.warning("Tool #{name} failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp find_tool_config(name, context) do
    tools = context[:tools] || context["tools"] || []

    Enum.find(tools, %{}, fn tool ->
      tool_name = tool[:name] || tool["name"]
      tool_name == name
    end)
  end

  defp infer_tool_type(name, context) do
    # Try to infer from context - check if there's an MCP server with this tool
    mcp_servers = context[:mcp_servers] || context["mcp_servers"] || []

    has_mcp =
      Enum.any?(mcp_servers, fn server ->
        server_tools = server[:tools] || server["tools"] || []
        Enum.any?(server_tools, fn t -> (t[:name] || t["name"]) == name end)
      end)

    if has_mcp, do: "mcp", else: "function"
  end

  # HTTP Tool Execution
  defp execute_http_tool(config, arguments, context, _timeout) do
    tool_config = config[:config] || config["config"] || config
    url_template = tool_config[:url] || tool_config["url"]
    method = String.downcase(tool_config[:method] || tool_config["method"] || "post")
    headers = tool_config[:headers] || tool_config["headers"] || %{}

    # Interpolate URL with arguments
    url = interpolate_template(url_template, Map.merge(context, arguments))

    opts = [
      method: String.to_existing_atom(method),
      url: url,
      headers: Map.to_list(headers)
    ]

    opts =
      if method in ["post", "put", "patch"] do
        Keyword.put(opts, :json, arguments)
      else
        opts
      end

    case Req.request(opts) do
      {:ok, %{status: status, body: body}} when status in 200..299 ->
        {:ok, %{status: status, response: body}}

      {:ok, %{status: status, body: body}} ->
        {:error, %{status: status, response: body}}

      {:error, reason} ->
        {:error, {:http_error, reason}}
    end
  end

  # MCP Tool Execution
  defp execute_mcp_tool(config, arguments, timeout) do
    tool_config = config[:config] || config["config"] || config
    server_id = tool_config[:server_id] || tool_config["server_id"]
    tool_name = tool_config[:tool_name] || tool_config["tool_name"]

    case server_id do
      nil ->
        {:error, "MCP tool missing server_id"}

      server_id ->
        try do
          server = MCP.get_server!(server_id)

          case MCP.call_tool(server, tool_name, arguments, timeout: timeout) do
            {:ok, result} ->
              {:ok, %{result: result.content, raw: result.raw, tool: tool_name}}

            {:error, reason} ->
              {:error, format_mcp_error(reason)}
          end
        rescue
          Ecto.NoResultsError ->
            {:error, "MCP server not found: #{server_id}"}
        end
    end
  end

  defp format_mcp_error({:connection_error, reason}), do: "Connection failed: #{inspect(reason)}"
  defp format_mcp_error({:tool_error, reason}), do: "Tool error: #{inspect(reason)}"
  defp format_mcp_error(reason) when is_binary(reason), do: reason
  defp format_mcp_error(reason), do: inspect(reason)

  # Function Tool Execution (placeholder for custom functions)
  defp execute_function_tool(_config, arguments, _context) do
    # Function tools would be implemented by the application
    # This is a placeholder that returns the arguments as acknowledgment
    {:ok, %{acknowledged: true, arguments: arguments}}
  end

  # Workflow Tool Execution (triggers another workflow)
  defp execute_workflow_tool(config, arguments, _context) do
    tool_config = config[:config] || config["config"] || config
    workflow_id = tool_config[:workflow_id] || tool_config["workflow_id"]

    if workflow_id do
      # Workflow execution would be handled by WorkflowExecutor
      # For now, return placeholder indicating workflow was triggered
      {:ok, %{workflow_triggered: workflow_id, input: arguments}}
    else
      {:error, "Workflow tool missing workflow_id"}
    end
  end

  # Knowledge Tool Execution
  defp execute_knowledge_tool(config, arguments, _context) do
    tool_config = config[:config] || config["config"] || config
    source_ids = tool_config[:knowledge_source_ids] || tool_config["knowledge_source_ids"] || []

    credential_id =
      tool_config[:embedding_credential_id] || tool_config["embedding_credential_id"]

    query = arguments["query"] || arguments[:query] || ""

    if Enum.empty?(source_ids) do
      {:error, "No knowledge sources configured for this tool"}
    else
      case Agentic.Knowledge.Search.hybrid_search(query,
             source_ids: source_ids,
             credential_id: credential_id,
             limit: 8
           ) do
        {:ok, results} ->
          formatted = format_knowledge_results(results)

          {:ok,
           %{
             results: formatted,
             query: query,
             result_count: length(results),
             sources_searched: length(source_ids)
           }}

        {:error, reason} ->
          {:error, "Knowledge search failed: #{inspect(reason)}"}
      end
    end
  end

  # Stripe Tool Execution
  defp execute_stripe_tool(config, arguments, _context) do
    tool_config = config[:config] || config["config"] || config
    credential_id = tool_config[:credential_id] || tool_config["credential_id"]

    if is_nil(credential_id) do
      {:error, "Stripe tool missing credential_id"}
    else
      try do
        credential = Agentic.Credentials.get_credential!(credential_id)

        case arguments do
          %{"action" => "create_payment_link"} ->
            line_items = arguments["line_items"] || []
            metadata = arguments["metadata"] || %{}
            mode = arguments["mode"] || "test"

            Agentic.Integrations.Stripe.Adapter.create_payment_link(credential, %{
              line_items: line_items,
              metadata: metadata,
              mode: mode,
              success_url: arguments["success_url"]
            })

          %{"action" => "check_order_status"} ->
            email = arguments["email"]
            mode = arguments["mode"] || tool_config["mode"] || "test"

            if is_nil(email) || email == "" do
              {:error, "Email is required to check order status"}
            else
              Agentic.Integrations.Stripe.Adapter.check_order_status(credential, %{
                email: email,
                mode: mode
              })
            end

          _ ->
            {:error, "Unknown Stripe action. Supported: create_payment_link, check_order_status"}
        end
      rescue
        Ecto.NoResultsError ->
          {:error, "Stripe credential not found: #{credential_id}"}
      end
    end
  end

  # NL Builder Tool Execution
  defp execute_nl_builder_tool(config, arguments) do
    tool_config = config[:config] || config["config"] || config
    tool_name = config[:name] || config["name"]

    Agentic.NLBuilder.Agent.execute_tool(tool_name, arguments, tool_config)
  end

  defp format_knowledge_results(results) do
    Enum.map(results, fn r ->
      %{
        content: r["content"],
        source_name: r["source_name"],
        chunk_index: r["chunk_index"],
        score: r["rrf_score"]
      }
    end)
  end

  defp interpolate_template(template, data) when is_binary(template) do
    Regex.replace(~r/\{\{(\w+(?:\.\w+)*)\}\}/, template, fn _, path ->
      value = get_in_path(data, path)
      to_string(value || "")
    end)
  end

  defp interpolate_template(template, _data), do: template

  defp get_in_path(data, path) when is_binary(path) do
    path
    |> String.split(".")
    |> Enum.reduce(data, fn key, acc ->
      case acc do
        %{^key => value} -> value
        map when is_map(map) -> Map.get(map, key) || Map.get(map, String.to_atom(key))
        _ -> nil
      end
    end)
  end

  defp unwrap_async_result({:ok, result}, _tool_call), do: result

  defp unwrap_async_result({:exit, :timeout}, tool_call) do
    name = get_in(tool_call, ["function", "name"]) || get_in(tool_call, [:function, :name])
    {:error, "Tool execution timed out: #{name}"}
  end

  defp unwrap_async_result({:exit, reason}, tool_call) do
    name = get_in(tool_call, ["function", "name"]) || get_in(tool_call, [:function, :name])
    {:error, "Tool execution crashed: #{name} - #{inspect(reason)}"}
  end

  defp generate_id do
    :crypto.strong_rand_bytes(8) |> Base.encode16(case: :lower)
  end

  @doc """
  Formats tool execution errors for LLM feedback.

  Converts error tuples to human-readable strings suitable for
  inclusion in conversation context so the LLM can retry or adapt.
  """
  @spec format_error_for_llm({:error, term()}) :: String.t()
  def format_error_for_llm({:error, %{status: status, response: body}}) do
    "HTTP error #{status}: #{truncate(inspect(body), 500)}"
  end

  def format_error_for_llm({:error, {:http_error, reason}}) do
    "HTTP request failed: #{truncate(inspect(reason), 500)}"
  end

  def format_error_for_llm({:error, reason}) when is_binary(reason) do
    truncate(reason, 500)
  end

  def format_error_for_llm({:error, reason}) do
    truncate(inspect(reason), 500)
  end

  defp truncate(string, max_length) when byte_size(string) > max_length do
    String.slice(string, 0, max_length) <> "..."
  end

  defp truncate(string, _), do: string
end
