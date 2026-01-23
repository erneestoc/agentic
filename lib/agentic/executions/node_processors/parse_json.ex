defmodule Agentic.Executions.NodeProcessors.ParseJson do
  @moduledoc """
  Processor for parse_json nodes.
  Extracts values from JSON data using JSONPath expressions.

  Config:
    - json_path (string): JSONPath expression to evaluate
    - source_field (string, optional): Field in context to parse; if nil, parses entire context

  Behavior:
    - Missing paths return nil (not an error)
    - Array paths (wildcards like $.users[*].name) return array of all matches
    - Invalid JSONPath syntax returns an error
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(node, context) do
    config = node.config

    json_path = config["json_path"] || config[:json_path]
    source_field = config["source_field"] || config[:source_field]

    # Get source data: either a specific field or the entire context
    source_data = get_source_data(context, source_field)

    # Parse string data if needed
    case ensure_parsed(source_data) do
      {:ok, data} ->
        evaluate_path(data, json_path)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp get_source_data(context, nil), do: context
  defp get_source_data(context, ""), do: context

  defp get_source_data(context, field) when is_binary(field) do
    field
    |> String.split(".")
    |> Enum.reduce(context, fn key, acc ->
      case acc do
        %{^key => value} -> value
        map when is_map(map) -> Map.get(map, key)
        _ -> nil
      end
    end)
  end

  defp ensure_parsed(data) when is_binary(data) do
    case Jason.decode(data) do
      {:ok, parsed} -> {:ok, parsed}
      {:error, _} -> {:error, :invalid_json}
    end
  end

  defp ensure_parsed(data) when is_map(data) or is_list(data), do: {:ok, data}
  defp ensure_parsed(nil), do: {:ok, nil}
  defp ensure_parsed(_), do: {:error, :unsupported_source_type}

  defp evaluate_path(nil, _json_path), do: {:ok, %{result: nil}}

  defp evaluate_path(data, json_path) do
    case ExJSONPath.eval(data, json_path) do
      {:ok, [single]} ->
        # Single match - return the value directly
        {:ok, %{result: single}}

      {:ok, []} ->
        # No matches - return nil (not error per requirements)
        {:ok, %{result: nil}}

      {:ok, matches} when is_list(matches) ->
        # Multiple matches - return as array
        {:ok, %{result: matches}}

      {:error, reason} ->
        # Invalid JSONPath syntax
        {:error, {:invalid_json_path, reason}}
    end
  end
end
