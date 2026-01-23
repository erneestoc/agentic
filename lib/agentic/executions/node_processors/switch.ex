defmodule Agentic.Executions.NodeProcessors.Switch do
  @moduledoc """
  Processor for switch nodes.
  Evaluates a field against multiple cases and routes to matching branches.

  Config:
    - field (string): The field in context to evaluate
    - cases (list): Each case has: value, operator (default "=="), branch (output handle name)
    - multi_match (boolean, default false): If true, all matching cases execute; if false, first match only

  Output:
    - matched_branches (list): Names of all branches that matched
    - {branch_name}: true for each matched branch
    - default: true if no cases matched

  Behavior:
    - No match continues workflow with default: true (not an error)
    - Expression evaluation uses shared ExpressionEval module
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Executions.ExpressionEval

  @impl true
  def execute(node, context) do
    config = node.config

    field = config["field"] || config[:field]
    cases = config["cases"] || config[:cases] || []
    multi_match = config["multi_match"] || config[:multi_match] || false

    # Get the field value to evaluate
    field_value = ExpressionEval.get_field_value(context, field)

    # Evaluate cases
    matched_branches = evaluate_cases(field_value, cases, multi_match)

    # Build output with matched branch flags
    output = build_output(matched_branches)

    {:ok, output}
  end

  defp evaluate_cases(field_value, cases, multi_match) do
    cases
    |> Enum.reduce_while([], fn case_config, acc ->
      value = case_config["value"] || case_config[:value]
      operator = case_config["operator"] || case_config[:operator] || "=="
      branch = case_config["branch"] || case_config[:branch]

      if ExpressionEval.evaluate(field_value, operator, value) do
        new_acc = [branch | acc]

        if multi_match do
          {:cont, new_acc}
        else
          # First match only - stop processing
          {:halt, new_acc}
        end
      else
        {:cont, acc}
      end
    end)
    |> Enum.reverse()
  end

  defp build_output([]) do
    # No matches - return default: true
    %{matched_branches: [], default: true}
  end

  defp build_output(matched_branches) do
    # Build output with branch flags
    base = %{matched_branches: matched_branches}

    Enum.reduce(matched_branches, base, fn branch, acc ->
      Map.put(acc, String.to_atom(branch), true)
    end)
  end
end
