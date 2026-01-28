defmodule Agentic.Executions.NodeProcessors.MCPTool do
  @moduledoc """
  Node processor for MCP tool execution.

  Calls a tool on a configured MCP server and returns results.
  Supports variable interpolation in arguments via {{variable}} syntax.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.MCP

  require Logger

  @impl true
  def execute(node, context) do
    config = node.config

    server_id = get_config_value(config, "server_id")
    tool_name = get_config_value(config, "tool_name")
    arguments_raw = get_config_value(config, "arguments") || "{}"
    timeout = get_config_value(config, "timeout") || 30_000
    on_error = get_config_value(config, "on_error") || "fail"

    # Validate required config
    with {:ok, server_id} <- require_value(server_id, "server_id"),
         {:ok, tool_name} <- require_value(tool_name, "tool_name"),
         {:ok, server} <- get_server(server_id),
         {:ok, arguments} <- parse_arguments(arguments_raw, context) do
      # Execute tool call
      case MCP.call_tool(server, tool_name, arguments, timeout: timeout) do
        {:ok, result} ->
          {:ok,
           %{
             result: result.content,
             raw: result.raw,
             tool: tool_name,
             server: server.name
           }}

        {:error, reason} ->
          handle_error(reason, on_error, tool_name)
      end
    else
      {:error, reason} ->
        handle_error(reason, on_error, tool_name || "unknown")
    end
  end

  defp get_config_value(config, key) do
    Map.get(config, key) || Map.get(config, String.to_atom(key))
  end

  defp require_value(nil, field), do: {:error, "#{field} is required"}
  defp require_value("", field), do: {:error, "#{field} is required"}
  defp require_value(value, _field), do: {:ok, value}

  defp get_server(server_id) do
    try do
      {:ok, MCP.get_server!(server_id)}
    rescue
      Ecto.NoResultsError ->
        {:error, "MCP server not found: #{server_id}"}
    end
  end

  defp parse_arguments(arguments_raw, context) when is_binary(arguments_raw) do
    # First, interpolate any {{variable}} expressions
    interpolated = interpolate_string(arguments_raw, context)

    # Then parse as JSON
    case Jason.decode(interpolated) do
      {:ok, args} when is_map(args) -> {:ok, args}
      {:ok, _} -> {:error, "Arguments must be a JSON object"}
      {:error, _} -> {:error, "Invalid JSON in arguments"}
    end
  end

  defp parse_arguments(arguments, _context) when is_map(arguments) do
    {:ok, arguments}
  end

  defp parse_arguments(_, _context) do
    {:ok, %{}}
  end

  defp interpolate_string(template, context) when is_binary(template) do
    Regex.replace(~r/\{\{(\w+(?:\.\w+)*)\}\}/, template, fn _, path ->
      value = get_in_path(context, path)
      to_string(value || "")
    end)
  end

  defp get_in_path(data, path) when is_binary(path) do
    path
    |> String.split(".")
    |> Enum.reduce(data, fn key, acc ->
      case acc do
        %{^key => value} -> value
        map when is_map(map) -> Map.get(map, key)
        _ -> nil
      end
    end)
  end

  defp handle_error(reason, "continue", tool_name) do
    Logger.warning("MCP tool #{tool_name} failed (continuing): #{inspect(reason)}")

    {:ok,
     %{
       error: format_error(reason),
       tool: tool_name,
       skipped: true
     }}
  end

  defp handle_error(reason, _fail, tool_name) do
    Logger.error("MCP tool #{tool_name} failed: #{inspect(reason)}")
    {:error, format_error(reason)}
  end

  defp format_error({:connection_error, reason}), do: "Connection failed: #{inspect(reason)}"
  defp format_error({:tool_error, reason}), do: "Tool error: #{inspect(reason)}"
  defp format_error({:mcp_error, reason}), do: "MCP error: #{inspect(reason)}"
  defp format_error(reason) when is_binary(reason), do: reason
  defp format_error(reason), do: inspect(reason)
end
