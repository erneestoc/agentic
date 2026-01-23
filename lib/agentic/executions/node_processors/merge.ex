defmodule Agentic.Executions.NodeProcessors.Merge do
  @moduledoc """
  Processor for merge nodes.
  Combines outputs from multiple parallel branches into a single context.

  Config:
    - conflict_strategy (string, default "last_wins"): How to handle key conflicts
    - fail_on_branch_error (boolean, default true): Fail merge if any branch failed

  Behavior:
    - Receives branch outputs via __merge_inputs__ context key (set by executor)
    - Performs shallow merge of all branch outputs
    - Last-wins conflict resolution (later branch overwrites earlier)
    - Branch ordering follows edge definition order for stable results
    - Fails if any branch errored and fail_on_branch_error is true

  Output:
    - merged (boolean): Always true
    - branch_count (integer): Number of branches merged
    - result (map): Merged output from all branches
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(node, context) do
    # Executor provides branch outputs under __merge_inputs__ key
    branch_outputs = context["__merge_inputs__"] || context[:__merge_inputs__] || []

    if Enum.empty?(branch_outputs) do
      # No branches to merge - just pass through
      {:ok, %{merged: true, branch_count: 0, result: %{}}}
    else
      # Check for branch errors if fail_on_branch_error is true
      fail_on_error = get_config(node, "fail_on_branch_error", true)

      errors =
        Enum.filter(branch_outputs, fn
          {:error, _} -> true
          _ -> false
        end)

      if fail_on_error && length(errors) > 0 do
        {:error, "Branch execution failed: #{inspect(hd(errors))}"}
      else
        # Filter to successful outputs only
        successful_outputs =
          branch_outputs
          |> Enum.filter(fn
            {:ok, _output} -> true
            # Already unwrapped map
            %{} = _output -> true
            _ -> false
          end)
          |> Enum.map(fn
            {:ok, output} -> output
            output -> output
          end)

        # Shallow merge in order (last wins)
        merged =
          Enum.reduce(successful_outputs, %{}, fn output, acc ->
            Map.merge(acc, output)
          end)

        {:ok,
         %{
           merged: true,
           branch_count: length(branch_outputs),
           result: merged
         }}
      end
    end
  end

  defp get_config(node, key, default) do
    config = node.config || %{}
    atom_key = String.to_atom(key)

    cond do
      Map.has_key?(config, key) -> config[key]
      Map.has_key?(config, atom_key) -> config[atom_key]
      true -> default
    end
  end
end
