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

  defp evaluate_edge_condition(%{condition: nil}, _output), do: true
  defp evaluate_edge_condition(%{condition: %{}}, _output), do: true

  defp evaluate_edge_condition(%{condition: condition}, output) when is_map(condition) do
    case condition do
      %{"type" => "output_equals", "handle" => handle, "value" => expected} ->
        Map.get(output, handle) == expected

      %{"type" => "output_truthy", "handle" => handle} ->
        !!Map.get(output, handle)

      _ ->
        true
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
      _ -> Agentic.Executions.NodeProcessors.Default
    end
  end
end
