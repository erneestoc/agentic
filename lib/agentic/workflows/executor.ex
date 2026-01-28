defmodule Agentic.Workflows.Executor do
  @moduledoc """
  Direct workflow executor with support for dry_run and trace modes.

  Used by the test panel for interactive workflow testing. Unlike the Oban-based
  WorkflowExecutor, this module executes workflows synchronously and supports:

  - `dry_run: true` - Simulates external action nodes instead of executing them
  - `trace: true` - Collects step-by-step results from each node

  ## Dry Run Mode

  When `dry_run: true` is passed in context, external action nodes return simulated
  results instead of performing actual operations:

  - `http_request` - Returns simulated response with URL/method info
  - `send_whatsapp` - Returns simulated send with recipient/message preview
  - `send_email` - Returns simulated send with recipient/subject info
  - `send_sms` - Returns simulated send with recipient/message preview
  - `send_slack` - Returns simulated send with channel/message info
  - `mcp_tool` - Returns simulated call with tool name/arguments

  AI nodes (ai_prompt, ai_classify, ai_extract, agent) execute normally since users
  want to see actual AI responses.

  ## Trace Mode

  When `trace: true` is passed in context, execution collects a trace list:

      [{node_id, node_name, status, output}, ...]

  The final result includes both the result and trace:

      {:ok, %{result: final_context, trace: trace_list}}
  """

  alias Agentic.Workflows

  require Logger

  @external_action_nodes ~w(http_request send_whatsapp send_email send_sms send_slack mcp_tool create_payment_link)

  @doc """
  Executes a workflow with the given context.

  ## Options in context

  - `:input` - Input data for the workflow
  - `:dry_run` - When true, simulates external action nodes
  - `:trace` - When true, collects step-by-step results

  ## Examples

      # Normal execution
      Executor.execute(workflow, %{input: %{"message" => "hello"}})

      # Dry run with trace
      Executor.execute(workflow, %{input: %{}, dry_run: true, trace: true})
  """
  def execute(workflow, context \\ %{}) do
    # Ensure workflow has graph loaded
    workflow =
      if Ecto.assoc_loaded?(workflow.nodes) do
        workflow
      else
        Workflows.get_workflow_with_graph!(workflow.id)
      end

    # Find start nodes (nodes with no incoming edges, or trigger nodes)
    start_nodes = find_start_nodes(workflow)

    # Initialize trace if enabled
    trace_enabled = Map.get(context, :trace, false)
    initial_trace = if trace_enabled, do: [], else: nil

    # Build execution state
    adjacency = build_adjacency(workflow)
    incoming = build_incoming_edges(workflow)
    merge_state = identify_merge_nodes(workflow, incoming)

    # Start with input data
    initial_context = Map.get(context, :input, %{})

    # Add dry_run flag to context if present
    initial_context =
      if Map.get(context, :dry_run, false) do
        Map.put(initial_context, :__dry_run__, true)
      else
        initial_context
      end

    try do
      {final_context, _merge_state, trace} =
        Enum.reduce(start_nodes, {initial_context, merge_state, initial_trace}, fn node,
                                                                                   {ctx, mstate,
                                                                                    tr} ->
          execute_node_and_successors(
            node,
            adjacency,
            incoming,
            workflow,
            ctx,
            mstate,
            tr
          )
        end)

      if trace_enabled do
        {:ok, %{result: final_context, trace: Enum.reverse(trace)}}
      else
        {:ok, final_context}
      end
    rescue
      e ->
        Logger.error("Workflow execution failed: #{Exception.message(e)}")
        {:error, Exception.message(e)}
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

  defp build_adjacency(workflow) do
    Enum.reduce(workflow.edges, %{}, fn edge, acc ->
      Map.update(acc, edge.source_node_id, [edge], &[edge | &1])
    end)
  end

  defp build_incoming_edges(workflow) do
    Enum.reduce(workflow.edges, %{}, fn edge, acc ->
      Map.update(acc, edge.target_node_id, [edge], &[edge | &1])
    end)
  end

  defp identify_merge_nodes(workflow, incoming) do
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

  defp execute_node_and_successors(
         node,
         adjacency,
         incoming,
         workflow,
         context,
         merge_state,
         trace
       ) do
    case execute_node(node, context) do
      {:ok, %{__loop__: true} = loop_output} ->
        # Handle loop iteration
        {result_context, result_trace} =
          handle_loop_iteration(
            node,
            adjacency,
            workflow,
            context,
            loop_output,
            trace
          )

        {result_context, merge_state, result_trace}

      {:ok, output} ->
        # Add to trace if enabled
        trace = add_to_trace(trace, node, :ok, output)

        # Merge output into context
        new_context = Map.merge(context, %{node.id => output})

        # Get successors and execute
        successors = get_successors(node.id, adjacency, workflow, output)

        Enum.reduce(successors, {new_context, merge_state, trace}, fn successor_node,
                                                                      {ctx, mstate, tr} ->
          if successor_node.type == "merge" do
            handle_merge_arrival(
              successor_node,
              node.id,
              output,
              adjacency,
              incoming,
              workflow,
              ctx,
              mstate,
              tr
            )
          else
            execute_node_and_successors(
              successor_node,
              adjacency,
              incoming,
              workflow,
              ctx,
              mstate,
              tr
            )
          end
        end)

      {:error, reason} ->
        _trace = add_to_trace(trace, node, :error, %{error: inspect(reason)})
        raise "Node execution failed: #{inspect(reason)}"

      :skip ->
        trace = add_to_trace(trace, node, :skipped, %{skipped: true})
        {context, merge_state, trace}
    end
  end

  defp handle_merge_arrival(
         merge_node,
         source_node_id,
         branch_output,
         adjacency,
         incoming,
         workflow,
         context,
         merge_state,
         trace
       ) do
    node_id = merge_node.id
    state = Map.get(merge_state, node_id)

    new_state = %{
      state
      | received: MapSet.put(state.received, source_node_id),
        outputs: state.outputs ++ [{source_node_id, branch_output}]
    }

    new_merge_state = Map.put(merge_state, node_id, new_state)

    edges = Map.get(incoming, node_id, [])

    executed_branches =
      Enum.filter(edges, fn edge ->
        Map.has_key?(context, edge.source_node_id)
      end)

    expected_count = max(length(executed_branches), 1)

    if MapSet.size(new_state.received) >= expected_count do
      sorted_outputs = sort_by_edge_order(new_state.outputs, incoming, node_id)
      merge_context = Map.put(context, :__merge_inputs__, Enum.map(sorted_outputs, &elem(&1, 1)))

      execute_node_and_successors(
        merge_node,
        adjacency,
        incoming,
        workflow,
        merge_context,
        new_merge_state,
        trace
      )
    else
      {context, new_merge_state, trace}
    end
  end

  defp sort_by_edge_order(outputs, incoming, merge_node_id) do
    edges = Map.get(incoming, merge_node_id, [])
    edge_order = edges |> Enum.with_index() |> Map.new(fn {e, i} -> {e.source_node_id, i} end)

    Enum.sort_by(outputs, fn {source_id, _} ->
      Map.get(edge_order, source_id, 999)
    end)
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
  defp evaluate_edge_condition(%{condition: condition}, _output) when condition == %{}, do: true

  defp evaluate_edge_condition(%{condition: condition}, output) when is_map(condition) do
    case condition do
      %{"type" => "output_equals", "handle" => handle, "value" => expected} ->
        get_output_value(output, handle) == expected

      %{"type" => "output_truthy", "handle" => handle} ->
        !!get_output_value(output, handle)

      %{"type" => "boolean_result", "expected" => expected} ->
        output_result =
          case Map.has_key?(output, :result) do
            true -> output[:result]
            false -> output["result"]
          end

        output_result == expected

      %{"type" => "field_equals", "field" => field, "value" => expected} ->
        get_nested_value(output, field) == expected

      %{"type" => "field_contains", "field" => field, "value" => substring} ->
        field_value = get_nested_value(output, field)
        is_binary(field_value) && String.contains?(field_value, substring)

      _ ->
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
        m when is_map(m) -> Map.get(m, key)
        _ -> nil
      end
    end)
  end

  defp get_nested_value(_, _), do: nil

  defp handle_loop_iteration(node, adjacency, workflow, context, loop_output, trace) do
    items = loop_output.items
    item_var = loop_output.item_variable
    index_var = loop_output.index_variable

    successors = get_successors(node.id, adjacency, workflow, %{})

    {results, final_context, final_trace} =
      items
      |> Enum.with_index()
      |> Enum.reduce({[], context, trace}, fn {item, index},
                                              {acc_results, acc_context, acc_trace} ->
        iter_context =
          acc_context
          |> inject_loop_variable(item_var, item)
          |> inject_loop_variable(index_var, index)

        {iter_result, new_context, new_trace} =
          execute_iteration_successors(successors, adjacency, workflow, iter_context, acc_trace)

        {[iter_result | acc_results], new_context, new_trace}
      end)

    loop_result = %{
      results: Enum.reverse(results),
      item_count: length(items),
      completed: true
    }

    trace = add_to_trace(final_trace, node, :ok, loop_result)
    new_context = Map.put(final_context, node.id, loop_result)
    clean_context = clean_loop_variables(new_context, item_var, index_var)

    {clean_context, trace}
  end

  defp execute_iteration_successors(successors, adjacency, workflow, iter_context, trace) do
    incoming = build_incoming_edges(workflow)
    merge_state = identify_merge_nodes(workflow, incoming)

    {final_context, _mstate, final_trace, outputs} =
      Enum.reduce(successors, {iter_context, merge_state, trace, []}, fn successor,
                                                                         {ctx, mstate, tr,
                                                                          acc_outputs} ->
        {result_ctx, result_mstate, result_trace} =
          execute_node_and_successors(successor, adjacency, incoming, workflow, ctx, mstate, tr)

        successor_output = Map.get(result_ctx, successor.id, %{})
        {result_ctx, result_mstate, result_trace, [successor_output | acc_outputs]}
      end)

    iteration_output =
      case outputs do
        [] -> %{}
        [single] -> single
        multiple -> Enum.reduce(Enum.reverse(multiple), %{}, &Map.merge(&2, &1))
      end

    {iteration_output, final_context, final_trace}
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
    case String.split(path, ".") do
      [single_key] -> Map.delete(context, single_key)
      [head | _tail] -> Map.delete(context, head)
    end
  end

  defp remove_loop_variable(context, _path), do: context

  defp add_to_trace(nil, _node, _status, _output), do: nil

  defp add_to_trace(trace, node, status, output) when is_list(trace) do
    [{node.id, node.name, status, output} | trace]
  end

  defp execute_node(node, context) do
    dry_run = Map.get(context, :__dry_run__, false)

    if dry_run && node.type in @external_action_nodes do
      simulate_node(node, context)
    else
      processor = get_processor(node.type)
      processor.execute(node, context)
    end
  end

  defp simulate_node(node, context) do
    config = node.config || %{}

    case node.type do
      "http_request" ->
        url = render_template(get_config_value(config, "url", ""), context)
        method = get_config_value(config, "method", "GET")

        {:ok,
         %{
           simulated: true,
           would_call: url,
           method: method,
           message: "HTTP request simulated in dry run mode"
         }}

      "send_whatsapp" ->
        to = render_template(get_config_value(config, "to", ""), context)
        message = render_template(get_config_value(config, "message", ""), context)

        {:ok,
         %{
           simulated: true,
           would_send_to: to,
           message_preview: String.slice(message, 0, 100),
           message: "WhatsApp message simulated in dry run mode"
         }}

      "send_email" ->
        to = render_template(get_config_value(config, "to", ""), context)
        subject = render_template(get_config_value(config, "subject", ""), context)

        {:ok,
         %{
           simulated: true,
           would_email: to,
           subject: subject,
           message: "Email send simulated in dry run mode"
         }}

      "send_sms" ->
        to = render_template(get_config_value(config, "to", ""), context)
        body = render_template(get_config_value(config, "body", ""), context)

        {:ok,
         %{
           simulated: true,
           would_send_to: to,
           message_preview: String.slice(body, 0, 100),
           message: "SMS send simulated in dry run mode"
         }}

      "send_slack" ->
        channel = render_template(get_config_value(config, "channel", ""), context)
        text = render_template(get_config_value(config, "text", ""), context)

        {:ok,
         %{
           simulated: true,
           would_post_to: channel,
           message_preview: String.slice(text, 0, 100),
           message: "Slack message simulated in dry run mode"
         }}

      "mcp_tool" ->
        tool_name = get_config_value(config, "tool_name", "")
        arguments = get_config_value(config, "arguments", "{}")

        {:ok,
         %{
           simulated: true,
           would_call_tool: tool_name,
           arguments: arguments,
           message: "MCP tool call simulated in dry run mode"
         }}

      "create_payment_link" ->
        {:ok,
         %{
           simulated: true,
           would_create: "Stripe Payment Link",
           message: "Payment link creation simulated in dry run mode"
         }}

      _ ->
        {:ok, %{simulated: true, message: "Node simulated in dry run mode"}}
    end
  end

  defp get_config_value(config, key, default) do
    Map.get(config, key) || Map.get(config, String.to_atom(key)) || default
  end

  defp render_template(template, context) when is_binary(template) do
    Regex.replace(~r/\{\{(\w+(?:\.\w+)*)\}\}/, template, fn _, path ->
      value = get_nested_value(context, path)
      to_string(value || "")
    end)
  end

  defp render_template(other, _context), do: to_string(other)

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
