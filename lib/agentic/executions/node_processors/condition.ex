defmodule Agentic.Executions.NodeProcessors.Condition do
  @moduledoc """
  Processor for condition nodes.
  Evaluates a condition and outputs to true or false handles.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(node, context) do
    config = node.config

    field = config["field"] || config[:field]
    operator = config["operator"] || config[:operator]
    value = config["value"] || config[:value]

    field_value = get_field_value(context, field)
    result = evaluate(field_value, operator, value)

    {:ok, %{result: result, true: result, false: !result}}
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

  defp evaluate(field_value, "==", value), do: to_string(field_value) == to_string(value)
  defp evaluate(field_value, "!=", value), do: to_string(field_value) != to_string(value)
  defp evaluate(field_value, ">", value), do: to_number(field_value) > to_number(value)
  defp evaluate(field_value, "<", value), do: to_number(field_value) < to_number(value)
  defp evaluate(field_value, ">=", value), do: to_number(field_value) >= to_number(value)
  defp evaluate(field_value, "<=", value), do: to_number(field_value) <= to_number(value)

  defp evaluate(field_value, "contains", value) when is_binary(field_value) do
    String.contains?(field_value, to_string(value))
  end

  defp evaluate(field_value, "contains", value) when is_list(field_value) do
    value in field_value
  end

  defp evaluate(_, _, _), do: false

  defp to_number(value) when is_number(value), do: value

  defp to_number(value) when is_binary(value) do
    case Float.parse(value) do
      {num, _} -> num
      :error -> 0
    end
  end

  defp to_number(_), do: 0
end
