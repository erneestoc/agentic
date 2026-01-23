defmodule Agentic.Executions.NodeProcessors.Loop do
  @moduledoc """
  Processor for loop nodes.
  Prepares iteration over an array, signaling to the executor to iterate
  and inject magic variables (loop.item, loop.index) for each iteration.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(node, context) do
    config = node.config
    items_field = config["items_field"] || config[:items_field]

    items = get_field_value(context, items_field) || []

    cond do
      is_nil(items_field) ->
        {:error, "Loop node requires 'items_field' configuration"}

      not is_list(items) ->
        {:error, "Loop items field '#{items_field}' is not an array"}

      true ->
        # Signal to executor that this is a loop node
        # Return the items array and loop config for executor to iterate
        {:ok,
         %{
           __loop__: true,
           items: items,
           item_count: length(items),
           item_variable: config["item_variable"] || config[:item_variable] || "loop.item",
           index_variable: config["index_variable"] || config[:index_variable] || "loop.index"
         }}
    end
  end

  defp get_field_value(context, field) when is_binary(field) do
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

  defp get_field_value(context, _), do: context
end
