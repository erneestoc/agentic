defmodule Agentic.Executions.ExpressionEval do
  @moduledoc """
  Shared expression evaluation for condition and switch nodes.

  Supports operators:
    - == : String equality (converts both to string)
    - != : String inequality
    - > : Numeric greater than
    - < : Numeric less than
    - >= : Numeric greater than or equal
    - <= : Numeric less than or equal
    - contains : Substring check for strings, membership for lists
    - regex : Regex pattern match

  Type coercion:
    - Equality (==, !=) converts values to strings
    - Numeric operators use to_number/1 (returns 0 for non-parseable values)
    - Invalid regex patterns return false (not error)
  """

  @doc """
  Evaluate a comparison expression.

  ## Examples

      iex> ExpressionEval.evaluate("hello", "contains", "ell")
      true

      iex> ExpressionEval.evaluate(10, ">", 5)
      true

      iex> ExpressionEval.evaluate("test@email.com", "regex", ".*@.*\\.com")
      true
  """
  @spec evaluate(term(), String.t(), term()) :: boolean()
  def evaluate(field_value, operator, expected)

  def evaluate(field_value, "==", value), do: to_string(field_value) == to_string(value)
  def evaluate(field_value, "!=", value), do: to_string(field_value) != to_string(value)
  def evaluate(field_value, ">", value), do: to_number(field_value) > to_number(value)
  def evaluate(field_value, "<", value), do: to_number(field_value) < to_number(value)
  def evaluate(field_value, ">=", value), do: to_number(field_value) >= to_number(value)
  def evaluate(field_value, "<=", value), do: to_number(field_value) <= to_number(value)

  def evaluate(field_value, "contains", value) when is_binary(field_value) do
    String.contains?(field_value, to_string(value))
  end

  def evaluate(field_value, "contains", value) when is_list(field_value) do
    value in field_value
  end

  def evaluate(field_value, "regex", pattern) when is_binary(field_value) do
    case Regex.compile(to_string(pattern)) do
      {:ok, regex} -> Regex.match?(regex, field_value)
      {:error, _} -> false
    end
  end

  # Catch-all for unknown operators or incompatible types
  def evaluate(_, _, _), do: false

  @doc """
  Get a field value from a map using dot notation path access.

  ## Examples

      iex> ExpressionEval.get_field_value(%{"user" => %{"name" => "Alice"}}, "user.name")
      "Alice"

      iex> ExpressionEval.get_field_value(%{"count" => 5}, "missing")
      nil
  """
  @spec get_field_value(map(), String.t() | nil) :: term()
  def get_field_value(context, field) when is_binary(field) do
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

  def get_field_value(context, _), do: context

  # Private helpers

  defp to_number(value) when is_number(value), do: value

  defp to_number(value) when is_binary(value) do
    case Float.parse(value) do
      {num, _} -> num
      :error -> 0
    end
  end

  defp to_number(_), do: 0
end
