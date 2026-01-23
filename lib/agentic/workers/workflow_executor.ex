defmodule Agentic.Workers.WorkflowExecutor do
  @moduledoc """
  Oban worker that executes workflows.
  """

  use Oban.Worker, queue: :workflows, max_attempts: 3

  alias Agentic.Workflows
  alias Agentic.Executions
  alias Agentic.Executions

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"execution_id" => execution_id}}) do
    execution = Executions.get_execution_with_details!(execution_id)

    case execution.status do
      "pending" ->
        run_workflow(execution)

      status ->
        Logger.warning("Execution #{execution_id} already in status: #{status}")
        :ok
    end
  end

  defp run_workflow(execution) do
    {:ok, execution} = Executions.start_execution(execution)

    workflow = Workflows.get_workflow_with_graph!(execution.workflow_id)

    # Find start nodes (trigger nodes with no incoming edges)
    start_nodes = find_start_nodes(workflow)

    # Initialize context with trigger data
    context = execution.trigger_data || %{}

    try do
      # Execute the workflow graph
      result = execute_graph(execution, workflow, start_nodes, context)

      {:ok, _} = Executions.complete_execution(execution, result)
      :ok
    rescue
      e ->
        Logger.error("Workflow execution failed: #{Exception.message(e)}")
        {:ok, _} = Executions.fail_execution(execution, Exception.message(e))
        {:error, e}
    end
  end

  defp find_start_nodes(workflow) do
    target_node_ids =
      workflow.edges
      |> Enum.map(& &1.target_node_id)
      |> MapSet.new()

    workflow.nodes
    |> Enum.filter(fn node ->
      String.starts_with?(node.type, "trigger_") ||
        !MapSet.member?(target_node_ids, node.id)
    end)
  end

  defp execute_graph(execution, workflow, start_nodes, initial_context) do
    # Build adjacency list for traversal
    adjacency = build_adjacency(workflow)

    # Execute nodes in topological order
    Enum.reduce(start_nodes, initial_context, fn node, context ->
      execute_node_and_successors(execution, node, adjacency, workflow, context)
    end)
  end

  defp build_adjacency(workflow) do
    Enum.reduce(workflow.edges, %{}, fn edge, acc ->
      Map.update(acc, edge.source_node_id, [edge], &[edge | &1])
    end)
  end

  defp execute_node_and_successors(execution, node, adjacency, workflow, context) do
    # Create and execute node
    {:ok, node_execution} = Executions.create_node_execution(execution, node.id, context)
    {:ok, node_execution} = Executions.start_node_execution(node_execution)

    case execute_node(node, context) do
      {:ok, %{__loop__: true} = loop_output} ->
        # Handle loop iteration
        handle_loop_iteration(execution, node, node_execution, adjacency, workflow, context, loop_output)

      {:ok, output} ->
        {:ok, _} = Executions.complete_node_execution(node_execution, output)

        # Merge output into context
        new_context = Map.merge(context, %{node.id => output})

        # Execute successors
        successors = get_successors(node.id, adjacency, workflow, output)

        Enum.reduce(successors, new_context, fn successor_node, ctx ->
          execute_node_and_successors(execution, successor_node, adjacency, workflow, ctx)
        end)

      {:error, reason} ->
        {:ok, _} = Executions.fail_node_execution(node_execution, inspect(reason))
        raise "Node execution failed: #{inspect(reason)}"

      :skip ->
        {:ok, _} = Executions.skip_node_execution(node_execution)
        context
    end
  end

  defp get_successors(node_id, adjacency, workflow, output) do
    edges = Map.get(adjacency, node_id, [])

    edges
    |> Enum.filter(fn edge -> evaluate_edge_condition(edge, output) end)
    |> Enum.map(fn edge ->
      Enum.find(workflow.nodes, &(&1.id == edge.target_node_id))
    end)
    |> Enum.reject(&is_nil/1)
  end

  # No condition or empty condition - always proceed
  defp evaluate_edge_condition(%{condition: nil}, _output), do: true
  defp evaluate_edge_condition(%{condition: condition}, _output) when condition == %{}, do: true

  defp evaluate_edge_condition(%{condition: condition}, output) when is_map(condition) do
    case condition do
      # Handle-based conditions (existing implementation)
      %{"type" => "output_equals", "handle" => handle, "value" => expected} ->
        get_output_value(output, handle) == expected

      %{"type" => "output_truthy", "handle" => handle} ->
        !!get_output_value(output, handle)

      # Boolean result conditions (for condition nodes that return true/false)
      %{"type" => "boolean_result", "expected" => expected} ->
        output_result = output[:result] || output["result"]
        output_result == expected

      # Field comparison conditions (for checking nested values)
      %{"type" => "field_equals", "field" => field, "value" => expected} ->
        get_nested_value(output, field) == expected

      %{"type" => "field_contains", "field" => field, "value" => substring} ->
        field_value = get_nested_value(output, field)
        is_binary(field_value) && String.contains?(field_value, substring)

      # Unknown condition type - log warning and allow (fail open for backward compat)
      unknown ->
        Logger.warning("Unknown edge condition type: #{inspect(unknown)}, allowing edge")
        true
    end
  end

  defp get_output_value(output, handle) do
    Map.get(output, handle) || Map.get(output, to_string(handle))
  end

  defp get_nested_value(map, field) when is_binary(field) do
    field
    |> String.split(".")
    |> Enum.reduce(map, fn key, acc ->
      case acc do
        %{^key => value} -> value
        m when is_map(m) -> Map.get(m, key) || Map.get(m, String.to_existing_atom(key))
        _ -> nil
      end
    end)
  rescue
    ArgumentError -> nil  # String.to_existing_atom fails if atom doesn't exist
  end

  defp get_nested_value(_, _), do: nil

  # Loop iteration handling
  defp handle_loop_iteration(execution, node, node_execution, adjacency, workflow, context, loop_output) do
    items = loop_output.items
    item_var = loop_output.item_variable
    index_var = loop_output.index_variable

    # Get successor nodes (nodes to execute for each iteration)
    # Pass empty map as output since loop doesn't have traditional output for edge conditions
    successors = get_successors(node.id, adjacency, workflow, %{})

    # Sequential iteration with fail-fast
    result =
      items
      |> Enum.with_index()
      |> Enum.reduce_while({:ok, [], context}, fn {item, index}, {:ok, acc_results, acc_context} ->
        # Inject magic variables into iteration context
        iter_context =
          acc_context
          |> inject_loop_variable(item_var, item)
          |> inject_loop_variable(index_var, index)

        # Execute all successors for this iteration
        case execute_iteration_successors(execution, successors, adjacency, workflow, iter_context) do
          {:ok, iteration_output, new_context} ->
            {:cont, {:ok, [iteration_output | acc_results], new_context}}

          {:error, reason} ->
            {:halt, {:error, reason}}
        end
      end)

    case result do
      {:ok, iteration_results, final_context} ->
        # Collect all iteration outputs into array
        loop_result = %{
          results: Enum.reverse(iteration_results),
          item_count: length(items),
          completed: true
        }

        # Complete the loop node execution
        {:ok, _} = Executions.complete_node_execution(node_execution, loop_result)

        # Merge loop result into context under node id
        new_context = Map.put(final_context, node.id, loop_result)

        # Clean up loop variables (they shouldn't persist after loop)
        clean_loop_variables(new_context, item_var, index_var)

      {:error, reason} ->
        {:ok, _} = Executions.fail_node_execution(node_execution, inspect(reason))
        raise "Loop iteration failed: #{inspect(reason)}"
    end
  end

  defp execute_iteration_successors(execution, successors, adjacency, workflow, iter_context) do
    # For each iteration, execute the successor subgraph fresh
    # Each successor chain executes sequentially within the iteration

    try do
      {final_context, outputs} =
        Enum.reduce(successors, {iter_context, []}, fn successor, {ctx, acc_outputs} ->
          # Execute this successor and its downstream nodes (normal traversal for the subgraph)
          result_ctx = execute_node_and_successors(execution, successor, adjacency, workflow, ctx)

          # Collect the successor's output from context
          successor_output = Map.get(result_ctx, successor.id, %{})
          {result_ctx, [successor_output | acc_outputs]}
        end)

      # Return the last successor's output as the iteration result
      # (or merged outputs if multiple successors)
      iteration_output =
        case outputs do
          [] -> %{}
          [single] -> single
          multiple -> Enum.reduce(Enum.reverse(multiple), %{}, &Map.merge(&2, &1))
        end

      {:ok, iteration_output, final_context}
    rescue
      e ->
        {:error, Exception.message(e)}
    end
  end

  defp inject_loop_variable(context, path, value) when is_binary(path) do
    parts = String.split(path, ".")
    put_nested(context, parts, value)
  end

  defp inject_loop_variable(context, _path, _value), do: context

  defp put_nested(map, [key], value), do: Map.put(map, key, value)

  defp put_nested(map, [head | tail], value) do
    nested = Map.get(map, head, %{})
    Map.put(map, head, put_nested(nested, tail, value))
  end

  defp clean_loop_variables(context, item_var, index_var) do
    context
    |> remove_loop_variable(item_var)
    |> remove_loop_variable(index_var)
  end

  defp remove_loop_variable(context, path) when is_binary(path) do
    parts = String.split(path, ".")

    case parts do
      [single_key] ->
        Map.delete(context, single_key)

      [head | tail] ->
        case Map.get(context, head) do
          nested when is_map(nested) ->
            updated_nested = remove_nested_key(nested, tail)

            if updated_nested == %{} do
              Map.delete(context, head)
            else
              Map.put(context, head, updated_nested)
            end

          _ ->
            context
        end
    end
  end

  defp remove_loop_variable(context, _path), do: context

  defp remove_nested_key(map, [key]), do: Map.delete(map, key)

  defp remove_nested_key(map, [head | tail]) do
    case Map.get(map, head) do
      nested when is_map(nested) ->
        updated = remove_nested_key(nested, tail)

        if updated == %{} do
          Map.delete(map, head)
        else
          Map.put(map, head, updated)
        end

      _ ->
        map
    end
  end

  defp execute_node(node, context) do
    processor = get_processor(node.type)
    processor.execute(node, context)
  end

  defp get_processor(type) do
    case type do
      "trigger_webhook" -> Agentic.Executions.NodeProcessors.TriggerWebhook
      "trigger_email" -> Agentic.Executions.NodeProcessors.TriggerEmail
      "trigger_whatsapp" -> Agentic.Executions.NodeProcessors.TriggerWhatsApp
      "trigger_schedule" -> Agentic.Executions.NodeProcessors.TriggerSchedule
      "llm_chat" -> Agentic.Executions.NodeProcessors.LLMChat
      "ai_assistant" -> Agentic.Executions.NodeProcessors.AIAssistant
      "ai_prompt" -> Agentic.Executions.NodeProcessors.AIPrompt
      "transform_data" -> Agentic.Executions.NodeProcessors.TransformData
      "condition" -> Agentic.Executions.NodeProcessors.Condition
      "http_request" -> Agentic.Executions.NodeProcessors.HTTPRequest
      "send_whatsapp" -> Agentic.Executions.NodeProcessors.SendWhatsApp
      "parse_json" -> Agentic.Executions.NodeProcessors.ParseJson
      "switch" -> Agentic.Executions.NodeProcessors.Switch
      "loop" -> Agentic.Executions.NodeProcessors.Loop
      _ -> Agentic.Executions.NodeProcessors.Default
    end
  end
end
