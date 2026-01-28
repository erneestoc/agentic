defmodule Agentic.WorkflowsFixtures do
  @moduledoc """
  Helper functions to build complete workflow graphs for testing.

  These fixtures create workflows with pre-connected nodes and edges,
  ready for execution testing.
  """

  import Agentic.Factory

  @doc """
  Creates a simple linear workflow: Trigger -> AI Prompt -> HTTP Request

  Returns {:ok, workflow} with nodes and edges preloaded.
  """
  def simple_linear_workflow(org) do
    workflow = insert(:workflow, organization: org)

    trigger = insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)
    ai_prompt = insert(:ai_prompt_node, workflow: workflow, position_x: 300.0, position_y: 100.0)

    http_request =
      insert(:http_request_node, workflow: workflow, position_x: 500.0, position_y: 100.0)

    insert(:edge, workflow: workflow, source_node: trigger, target_node: ai_prompt)
    insert(:edge, workflow: workflow, source_node: ai_prompt, target_node: http_request)

    {:ok, Agentic.Repo.preload(workflow, [:nodes, :edges])}
  end

  @doc """
  Creates a workflow with HTTP node for dry_run testing: Trigger -> HTTP Request

  Returns {:ok, workflow} with nodes and edges preloaded.
  """
  def workflow_with_http_node(org) do
    workflow = insert(:workflow, organization: org)

    trigger = insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

    http_request =
      insert(:http_request_node,
        workflow: workflow,
        position_x: 300.0,
        position_y: 100.0,
        config: %{
          "url" => "https://api.example.com/submit",
          "method" => "POST",
          "body" => "{\"data\": \"{{input.message}}\"}"
        }
      )

    insert(:edge, workflow: workflow, source_node: trigger, target_node: http_request)

    {:ok, Agentic.Repo.preload(workflow, [:nodes, :edges])}
  end

  @doc """
  Creates a workflow with a node configured to fail.

  Returns {:ok, workflow} with nodes and edges preloaded.
  """
  def workflow_that_fails(org) do
    workflow = insert(:workflow, organization: org)

    trigger = insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

    # AI prompt with missing required credential - will fail
    failing_node =
      insert(:node,
        workflow: workflow,
        name: "Failing Node",
        type: "ai_prompt",
        position_x: 300.0,
        position_y: 100.0,
        config: %{
          "prompt" => "This will fail",
          "credential_id" => Ecto.UUID.generate()
        }
      )

    insert(:edge, workflow: workflow, source_node: trigger, target_node: failing_node)

    {:ok, Agentic.Repo.preload(workflow, [:nodes, :edges])}
  end

  @doc """
  Creates a workflow with conditional branching.

  Trigger -> Condition -> (true) -> Node A
                       -> (false) -> Node B

  Returns {:ok, workflow} with nodes and edges preloaded.
  """
  def workflow_with_condition(org) do
    workflow = insert(:workflow, organization: org)

    trigger = insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 200.0)

    condition =
      insert(:condition_node,
        workflow: workflow,
        position_x: 300.0,
        position_y: 200.0,
        config: %{"expression" => "input.value > 10"}
      )

    node_true =
      insert(:node,
        workflow: workflow,
        name: "True Branch",
        type: "transform_data",
        position_x: 500.0,
        position_y: 100.0,
        config: %{"expression" => "{result: \"value was high\"}"}
      )

    node_false =
      insert(:node,
        workflow: workflow,
        name: "False Branch",
        type: "transform_data",
        position_x: 500.0,
        position_y: 300.0,
        config: %{"expression" => "{result: \"value was low\"}"}
      )

    insert(:edge, workflow: workflow, source_node: trigger, target_node: condition)

    insert(:conditional_edge,
      workflow: workflow,
      source_node: condition,
      target_node: node_true,
      condition: %{"type" => "boolean_result", "expected" => true},
      label: "true"
    )

    insert(:conditional_edge,
      workflow: workflow,
      source_node: condition,
      target_node: node_false,
      condition: %{"type" => "boolean_result", "expected" => false},
      label: "false"
    )

    {:ok, Agentic.Repo.preload(workflow, [:nodes, :edges])}
  end

  @doc """
  Creates a workflow with loop iteration.

  Trigger -> Loop -> Transform -> (continues loop)

  Returns {:ok, workflow} with nodes and edges preloaded.
  """
  def workflow_with_loop(org) do
    workflow = insert(:workflow, organization: org)

    trigger = insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

    loop_node =
      insert(:loop_node,
        workflow: workflow,
        position_x: 300.0,
        position_y: 100.0,
        config: %{
          "items_field" => "items",
          "item_variable" => "loop.item",
          "index_variable" => "loop.index"
        }
      )

    transform =
      insert(:node,
        workflow: workflow,
        name: "Transform Item",
        type: "transform_data",
        position_x: 500.0,
        position_y: 100.0,
        config: %{"expression" => "{processed: loop.item, index: loop.index}"}
      )

    insert(:edge, workflow: workflow, source_node: trigger, target_node: loop_node)
    insert(:edge, workflow: workflow, source_node: loop_node, target_node: transform)

    {:ok, Agentic.Repo.preload(workflow, [:nodes, :edges])}
  end

  @doc """
  Creates a workflow with merge node that combines parallel branches.

  Trigger -> Branch A -> Merge
          -> Branch B ->

  Returns {:ok, workflow} with nodes and edges preloaded.
  """
  def workflow_with_merge(org) do
    workflow = insert(:workflow, organization: org)

    trigger = insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 200.0)

    branch_a =
      insert(:node,
        workflow: workflow,
        name: "Branch A",
        type: "transform_data",
        position_x: 300.0,
        position_y: 100.0,
        config: %{"expression" => "{branch: \"a\", value: input.x}"}
      )

    branch_b =
      insert(:node,
        workflow: workflow,
        name: "Branch B",
        type: "transform_data",
        position_x: 300.0,
        position_y: 300.0,
        config: %{"expression" => "{branch: \"b\", value: input.y}"}
      )

    merge =
      insert(:merge_node,
        workflow: workflow,
        position_x: 500.0,
        position_y: 200.0
      )

    insert(:edge, workflow: workflow, source_node: trigger, target_node: branch_a)
    insert(:edge, workflow: workflow, source_node: trigger, target_node: branch_b)
    insert(:edge, workflow: workflow, source_node: branch_a, target_node: merge)
    insert(:edge, workflow: workflow, source_node: branch_b, target_node: merge)

    {:ok, Agentic.Repo.preload(workflow, [:nodes, :edges])}
  end

  @doc """
  Creates a workflow with switch node for multi-way routing.

  Trigger -> Switch -> Case A
                    -> Case B
                    -> Default

  Returns {:ok, workflow} with nodes and edges preloaded.
  """
  def workflow_with_switch(org) do
    workflow = insert(:workflow, organization: org)

    trigger = insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 200.0)

    switch_node =
      insert(:switch_node,
        workflow: workflow,
        position_x: 300.0,
        position_y: 200.0,
        config: %{
          "input_field" => "input.category",
          "cases" => [
            %{"value" => "urgent", "handle" => "urgent"},
            %{"value" => "normal", "handle" => "normal"}
          ],
          "default_handle" => "default"
        }
      )

    case_urgent =
      insert(:node,
        workflow: workflow,
        name: "Urgent Handler",
        type: "transform_data",
        position_x: 500.0,
        position_y: 100.0,
        config: %{"expression" => "{priority: \"high\"}"}
      )

    case_normal =
      insert(:node,
        workflow: workflow,
        name: "Normal Handler",
        type: "transform_data",
        position_x: 500.0,
        position_y: 200.0,
        config: %{"expression" => "{priority: \"normal\"}"}
      )

    case_default =
      insert(:node,
        workflow: workflow,
        name: "Default Handler",
        type: "transform_data",
        position_x: 500.0,
        position_y: 300.0,
        config: %{"expression" => "{priority: \"low\"}"}
      )

    insert(:edge, workflow: workflow, source_node: trigger, target_node: switch_node)

    insert(:edge,
      workflow: workflow,
      source_node: switch_node,
      target_node: case_urgent,
      source_handle: "urgent",
      condition: %{"type" => "output_equals", "handle" => "category", "value" => "urgent"}
    )

    insert(:edge,
      workflow: workflow,
      source_node: switch_node,
      target_node: case_normal,
      source_handle: "normal",
      condition: %{"type" => "output_equals", "handle" => "category", "value" => "normal"}
    )

    insert(:edge,
      workflow: workflow,
      source_node: switch_node,
      target_node: case_default,
      source_handle: "default"
    )

    {:ok, Agentic.Repo.preload(workflow, [:nodes, :edges])}
  end
end
