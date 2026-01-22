defmodule Agentic.Executions.NodeProcessors.TransformData do
  @moduledoc """
  Processor for data transformation nodes.
  Currently supports basic JSON path extraction and mapping.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(node, context) do
    config = node.config

    input_mapping = config["input_mapping"] || config[:input_mapping] || %{}
    output_mapping = config["output_mapping"] || config[:output_mapping] || %{}

    # Apply input mapping to extract values from context
    input =
      Enum.reduce(input_mapping, %{}, fn {key, path}, acc ->
        value = get_in_path(context, path)
        Map.put(acc, key, value)
      end)

    # Apply output mapping to transform the result
    output =
      Enum.reduce(output_mapping, %{}, fn {key, path}, acc ->
        value = get_in_path(input, path)
        Map.put(acc, key, value)
      end)

    {:ok, %{output: output}}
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

  defp get_in_path(data, path) when is_list(path) do
    get_in(data, path)
  end

  defp get_in_path(data, _), do: data
end
