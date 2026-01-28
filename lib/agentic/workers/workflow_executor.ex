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

    # Build reverse adjacency (incoming edges per node)
    incoming = build_incoming_edges(workflow)

    # Track merge state: %{merge_node_id => %{expected: N, received: MapSet, outputs: []}}
    merge_state = identify_merge_nodes(workflow, incoming)

    # Execute with merge awareness
    {final_context, _merge_state} =
      Enum.reduce(start_nodes, {initial_context, merge_state}, fn node, {context, mstate} ->
        execute_node_and_successors_with_merge(
          execution,
          node,
          adjacency,
          incoming,
          workflow,
          context,
          mstate
        )
      end)

    final_context
  end

  defp build_incoming_edges(workflow) do
    Enum.reduce(workflow.edges, %{}, fn edge, acc ->
      Map.update(acc, edge.target_node_id, [edge], &[edge | &1])
    end)
  end

  defp identify_merge_nodes(workflow, incoming) do
    # Find nodes with type "merge" and count their incoming edges
    workflow.nodes
    |> Enum.filter(fn node -> node.type == "merge" end)
    |> Enum.reduce(%{}, fn node, acc ->
      incoming_count = length(Map.get(incoming, node.id, []))

      Map.put(acc, node.id, %{
        expected: incoming_count,
        received: MapSet.new(),
        outputs: []
      })
    end)
  end

  defp build_adjacency(workflow) do
    Enum.reduce(workflow.edges, %{}, fn edge, acc ->
      Map.update(acc, edge.source_node_id, [edge], &[edge | &1])
    end)
  end

  # Merge-aware node execution - tracks merge synchronization state
  defp execute_node_and_successors_with_merge(
         execution,
         node,
         adjacency,
         incoming,
         workflow,
         context,
         merge_state
       ) do
    # Create and execute node
    {:ok, node_execution} = Executions.create_node_execution(execution, node.id, context)
    {:ok, node_execution} = Executions.start_node_execution(node_execution)

    case execute_node(node, context) do
      {:ok, %{__loop__: true} = loop_output} ->
        # Handle loop iteration (loops don't interact with merge state for now)
        result_context =
          handle_loop_iteration(
            execution,
            node,
            node_execution,
            adjacency,
            workflow,
            context,
            loop_output
          )

        {result_context, merge_state}

      {:ok, output} ->
        {:ok, _} = Executions.complete_node_execution(node_execution, output)

        # Merge output into context
        new_context = Map.merge(context, %{node.id => output})

        # Get successors and process with merge awareness
        successors = get_successors(node.id, adjacency, workflow, output)

        Enum.reduce(successors, {new_context, merge_state}, fn successor_node, {ctx, mstate} ->
          if successor_node.type == "merge" do
            # Don't execute merge yet - register this branch's arrival
            handle_merge_arrival(
              execution,
              successor_node,
              node.id,
              output,
              adjacency,
              incoming,
              workflow,
              ctx,
              mstate
            )
          else
            # Normal node execution
            execute_node_and_successors_with_merge(
              execution,
              successor_node,
              adjacency,
              incoming,
              workflow,
              ctx,
              mstate
            )
          end
        end)

      {:error, reason} ->
        {:ok, _} = Executions.fail_node_execution(node_execution, inspect(reason))
        raise "Node execution failed: #{inspect(reason)}"

      :skip ->
        {:ok, _} = Executions.skip_node_execution(node_execution)
        {context, merge_state}
    end
  end

  defp handle_merge_arrival(
         execution,
         merge_node,
         source_node_id,
         branch_output,
         adjacency,
         incoming,
         workflow,
         context,
         merge_state
       ) do
    node_id = merge_node.id
    state = Map.get(merge_state, node_id)

    # Register this branch's arrival
    new_state = %{
      state
      | received: MapSet.put(state.received, source_node_id),
        outputs: state.outputs ++ [{source_node_id, branch_output}]
    }

    new_merge_state = Map.put(merge_state, node_id, new_state)

    # Check if all EXECUTED branches have arrived
    # Compare against incoming edges where the source node exists in context (was executed)
    edges = Map.get(incoming, node_id, [])

    executed_branches =
      Enum.filter(edges, fn edge ->
        Map.has_key?(context, edge.source_node_id)
      end)

    expected_count = max(length(executed_branches), 1)

    if MapSet.size(new_state.received) >= expected_count do
      # All executed branches ready - execute merge
      # Sort outputs by edge definition order for stable "last wins"
      sorted_outputs = sort_by_edge_order(new_state.outputs, incoming, node_id)
      merge_context = Map.put(context, :__merge_inputs__, Enum.map(sorted_outputs, &elem(&1, 1)))

      # Execute merge node and continue
      execute_node_and_successors_with_merge(
        execution,
        merge_node,
        adjacency,
        incoming,
        workflow,
        merge_context,
        new_merge_state
      )
    else
      # Still waiting for other branches
      {context, new_merge_state}
    end
  end

  defp sort_by_edge_order(outputs, incoming, merge_node_id) do
    # Get incoming edges in their definition order
    edges = Map.get(incoming, merge_node_id, [])
    edge_order = edges |> Enum.with_index() |> Map.new(fn {e, i} -> {e.source_node_id, i} end)

    # Sort outputs by their source node's edge order
    Enum.sort_by(outputs, fn {source_id, _} ->
      Map.get(edge_order, source_id, 999)
    end)
  end

  # Legacy non-merge-aware execution (still used by loop iteration handling)
  defp execute_node_and_successors(execution, node, adjacency, workflow, context) do
    # Create and execute node
    {:ok, node_execution} = Executions.create_node_execution(execution, node.id, context)
    {:ok, node_execution} = Executions.start_node_execution(node_execution)

    case execute_node(node, context) do
      {:ok, %{__loop__: true} = loop_output} ->
        # Handle loop iteration
        handle_loop_iteration(
          execution,
          node,
          node_execution,
          adjacency,
          workflow,
          context,
          loop_output
        )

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
    # String.to_existing_atom fails if atom doesn't exist
    ArgumentError -> nil
  end

  defp get_nested_value(_, _), do: nil

  # Loop iteration handling
  defp handle_loop_iteration(
         execution,
         node,
         node_execution,
         adjacency,
         workflow,
         context,
         loop_output
       ) do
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
      |> Enum.reduce_while({:ok, [], context}, fn {item, index},
                                                  {:ok, acc_results, acc_context} ->
        # Inject magic variables into iteration context
        iter_context =
          acc_context
          |> inject_loop_variable(item_var, item)
          |> inject_loop_variable(index_var, index)

        # Execute all successors for this iteration
        case execute_iteration_successors(
               execution,
               successors,
               adjacency,
               workflow,
               iter_context
             ) do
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
      "trigger_stripe" -> Agentic.Executions.NodeProcessors.TriggerWebhook
      "llm_chat" -> Agentic.Executions.NodeProcessors.LLMChat
      "ai_assistant" -> Agentic.Executions.NodeProcessors.AIAssistant
      "ai_prompt" -> Agentic.Executions.NodeProcessors.AIPrompt
      "ai_classify" -> Agentic.Executions.NodeProcessors.AIClassify
      "ai_extract" -> Agentic.Executions.NodeProcessors.AIExtract
      "extract_text" -> Agentic.Executions.NodeProcessors.ExtractText
      "agent" -> Agentic.Executions.NodeProcessors.Agent
      "transform_data" -> Agentic.Executions.NodeProcessors.TransformData
      "condition" -> Agentic.Executions.NodeProcessors.Condition
      "http_request" -> Agentic.Executions.NodeProcessors.HTTPRequest
      "send_whatsapp" -> Agentic.Executions.NodeProcessors.SendWhatsApp
      "send_sms" -> Agentic.Executions.NodeProcessors.SendSMS
      "trigger_sms" -> Agentic.Executions.NodeProcessors.TriggerSMS
      "send_slack" -> Agentic.Executions.NodeProcessors.SendSlack
      "trigger_slack" -> Agentic.Executions.NodeProcessors.TriggerSlack
      "mcp_tool" -> Agentic.Executions.NodeProcessors.MCPTool
      "parse_json" -> Agentic.Executions.NodeProcessors.ParseJson
      "switch" -> Agentic.Executions.NodeProcessors.Switch
      "loop" -> Agentic.Executions.NodeProcessors.Loop
      "merge" -> Agentic.Executions.NodeProcessors.Merge
      "create_payment_link" -> Agentic.Executions.NodeProcessors.CreatePaymentLink
      _ -> Agentic.Executions.NodeProcessors.Default
    end
  end
end
