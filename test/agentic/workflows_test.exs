defmodule Agentic.WorkflowsTest do
  use Agentic.DataCase, async: true

  import Agentic.Factory

  alias Agentic.Workflows
  alias Agentic.Workflows.{Workflow, Node, Edge, Trigger, WorkflowVersion, TestCase}

  describe "list_workflows/1" do
    test "returns workflows for the given organization" do
      org = insert(:organization)
      workflow1 = insert(:workflow, organization: org)
      workflow2 = insert(:workflow, organization: org)

      result = Workflows.list_workflows(org)
      ids = Enum.map(result, & &1.id)

      assert workflow1.id in ids
      assert workflow2.id in ids
    end

    test "excludes workflows from other organizations" do
      org1 = insert(:organization)
      org2 = insert(:organization)
      insert(:workflow, organization: org1)
      insert(:workflow, organization: org2)

      result = Workflows.list_workflows(org1)
      assert length(result) == 1
    end

    test "returns a list (order by updated_at desc)" do
      org = insert(:organization)
      insert(:workflow, organization: org)
      insert(:workflow, organization: org)

      result = Workflows.list_workflows(org)
      assert length(result) == 2
    end
  end

  describe "get_workflow!/1" do
    test "returns the workflow with the given id" do
      workflow = insert(:workflow)
      fetched = Workflows.get_workflow!(workflow.id)
      assert fetched.id == workflow.id
    end

    test "raises when workflow does not exist" do
      assert_raise Ecto.NoResultsError, fn ->
        Workflows.get_workflow!(Ecto.UUID.generate())
      end
    end
  end

  describe "get_workflow!/2 (org-scoped)" do
    test "returns workflow belonging to the given org" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org)
      fetched = Workflows.get_workflow!(org, workflow.id)
      assert fetched.id == workflow.id
    end

    test "raises when workflow belongs to a different org" do
      org1 = insert(:organization)
      org2 = insert(:organization)
      workflow = insert(:workflow, organization: org1)

      assert_raise Ecto.NoResultsError, fn ->
        Workflows.get_workflow!(org2, workflow.id)
      end
    end
  end

  describe "get_workflow_with_graph!/1" do
    test "returns workflow with preloaded nodes, edges, and triggers" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org)
      node1 = insert(:node, workflow: workflow)
      node2 = insert(:node, workflow: workflow)

      insert(:edge,
        workflow: workflow,
        source_node: node1,
        target_node: node2
      )

      insert(:trigger, workflow: workflow, type: "webhook")

      fetched = Workflows.get_workflow_with_graph!(workflow.id)

      assert fetched.id == workflow.id
      assert length(fetched.nodes) == 2
      assert length(fetched.edges) == 1
      assert length(fetched.triggers) == 1
    end
  end

  describe "get_workflow_with_graph!/2 (org-scoped)" do
    test "returns workflow with preloaded associations scoped to org" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org)
      insert(:node, workflow: workflow)

      fetched = Workflows.get_workflow_with_graph!(org, workflow.id)
      assert fetched.id == workflow.id
      assert length(fetched.nodes) == 1
    end

    test "raises when workflow belongs to different org" do
      org1 = insert(:organization)
      org2 = insert(:organization)
      workflow = insert(:workflow, organization: org1)

      assert_raise Ecto.NoResultsError, fn ->
        Workflows.get_workflow_with_graph!(org2, workflow.id)
      end
    end
  end

  describe "create_workflow/2" do
    test "creates a workflow with valid attrs" do
      org = insert(:organization)
      attrs = %{name: "My Workflow", description: "A test workflow"}

      assert {:ok, %Workflow{} = workflow} = Workflows.create_workflow(org, attrs)
      assert workflow.name == "My Workflow"
      assert workflow.description == "A test workflow"
      assert workflow.organization_id == org.id
      assert workflow.status == "draft"
      assert workflow.version == 1
    end

    test "returns error with invalid attrs (missing name)" do
      org = insert(:organization)
      assert {:error, changeset} = Workflows.create_workflow(org, %{})
      assert %{name: ["can't be blank"]} = errors_on(changeset)
    end

    test "returns error with invalid status" do
      org = insert(:organization)
      attrs = %{name: "Test", status: "invalid_status"}
      assert {:error, changeset} = Workflows.create_workflow(org, attrs)
      assert %{status: ["is invalid"]} = errors_on(changeset)
    end
  end

  describe "update_workflow/2" do
    test "updates an existing workflow" do
      workflow = insert(:workflow)
      assert {:ok, updated} = Workflows.update_workflow(workflow, %{name: "Updated Name"})
      assert updated.name == "Updated Name"
    end

    test "returns error with invalid attrs" do
      workflow = insert(:workflow)
      assert {:error, changeset} = Workflows.update_workflow(workflow, %{name: ""})
      assert %{name: ["can't be blank"]} = errors_on(changeset)
    end
  end

  describe "delete_workflow/1" do
    test "deletes a workflow" do
      workflow = insert(:workflow)
      assert {:ok, %Workflow{}} = Workflows.delete_workflow(workflow)

      assert_raise Ecto.NoResultsError, fn ->
        Workflows.get_workflow!(workflow.id)
      end
    end
  end

  describe "change_workflow/2" do
    test "returns a changeset" do
      workflow = insert(:workflow)
      changeset = Workflows.change_workflow(workflow, %{name: "New Name"})
      assert %Ecto.Changeset{} = changeset
    end
  end

  describe "activate_workflow/1" do
    test "changes workflow status to active" do
      workflow = insert(:workflow, status: "draft")
      assert {:ok, activated} = Workflows.activate_workflow(workflow)
      assert activated.status == "active"
    end
  end

  describe "pause_workflow/1" do
    test "changes workflow status to paused" do
      workflow = insert(:active_workflow)
      assert {:ok, paused} = Workflows.pause_workflow(workflow)
      assert paused.status == "paused"
    end
  end

  describe "increment_version/1" do
    test "increments the workflow version" do
      workflow = insert(:workflow, version: 1)
      assert {:ok, updated} = Workflows.increment_version(workflow)
      assert updated.version == 2
    end
  end

  ## Nodes

  describe "list_nodes/1" do
    test "returns nodes for the given workflow" do
      workflow = insert(:workflow)
      node1 = insert(:node, workflow: workflow)
      node2 = insert(:node, workflow: workflow)
      other_workflow = insert(:workflow)
      insert(:node, workflow: other_workflow)

      result = Workflows.list_nodes(workflow)
      ids = Enum.map(result, & &1.id)
      assert node1.id in ids
      assert node2.id in ids
      assert length(result) == 2
    end
  end

  describe "get_node!/1" do
    test "returns the node with the given id" do
      node = insert(:node)
      fetched = Workflows.get_node!(node.id)
      assert fetched.id == node.id
    end

    test "raises when node does not exist" do
      assert_raise Ecto.NoResultsError, fn ->
        Workflows.get_node!(Ecto.UUID.generate())
      end
    end
  end

  describe "create_node/2" do
    test "creates a node with valid attrs" do
      workflow = insert(:workflow)

      attrs = %{
        name: "Transform",
        type: "transform_data",
        position_x: 200.0,
        position_y: 300.0,
        config: %{}
      }

      assert {:ok, %Node{} = node} = Workflows.create_node(workflow, attrs)
      assert node.name == "Transform"
      assert node.workflow_id == workflow.id
    end
  end

  describe "update_node/2" do
    test "updates an existing node" do
      node = insert(:node)
      assert {:ok, updated} = Workflows.update_node(node, %{name: "Updated Node"})
      assert updated.name == "Updated Node"
    end
  end

  describe "update_node_position/3" do
    test "updates node position" do
      node = insert(:node, position_x: 0.0, position_y: 0.0)
      assert {:ok, updated} = Workflows.update_node_position(node, 150.0, 250.0)
      assert updated.position_x == 150.0
      assert updated.position_y == 250.0
    end
  end

  describe "delete_node/1" do
    test "deletes a node and its connected edges" do
      workflow = insert(:workflow)
      node1 = insert(:node, workflow: workflow)
      node2 = insert(:node, workflow: workflow)
      node3 = insert(:node, workflow: workflow)

      insert(:edge, workflow: workflow, source_node: node1, target_node: node2)
      insert(:edge, workflow: workflow, source_node: node2, target_node: node3)

      assert {:ok, _} = Workflows.delete_node(node2)

      # Edges connected to node2 should be deleted
      assert Workflows.list_edges(workflow) == []
    end
  end

  describe "change_node/2" do
    test "returns a changeset" do
      node = insert(:node)
      changeset = Workflows.change_node(node, %{name: "New"})
      assert %Ecto.Changeset{} = changeset
    end
  end

  ## Edges

  describe "list_edges/1" do
    test "returns edges for the given workflow" do
      workflow = insert(:workflow)
      node1 = insert(:node, workflow: workflow)
      node2 = insert(:node, workflow: workflow)
      edge = insert(:edge, workflow: workflow, source_node: node1, target_node: node2)

      result = Workflows.list_edges(workflow)
      assert length(result) == 1
      assert hd(result).id == edge.id
    end
  end

  describe "get_edge!/1" do
    test "returns the edge with the given id" do
      edge = insert(:edge)
      fetched = Workflows.get_edge!(edge.id)
      assert fetched.id == edge.id
    end
  end

  describe "create_edge/2" do
    test "creates an edge between nodes" do
      workflow = insert(:workflow)
      node1 = insert(:node, workflow: workflow)
      node2 = insert(:node, workflow: workflow)

      attrs = %{
        source_node_id: node1.id,
        target_node_id: node2.id,
        source_handle: "output",
        target_handle: "input"
      }

      assert {:ok, %Edge{} = edge} = Workflows.create_edge(workflow, attrs)
      assert edge.source_node_id == node1.id
      assert edge.target_node_id == node2.id
    end
  end

  describe "update_edge/2" do
    test "updates an existing edge" do
      edge = insert(:edge)
      assert {:ok, updated} = Workflows.update_edge(edge, %{label: "true"})
      assert updated.label == "true"
    end
  end

  describe "delete_edge/1" do
    test "deletes an edge" do
      edge = insert(:edge)
      assert {:ok, %Edge{}} = Workflows.delete_edge(edge)

      assert_raise Ecto.NoResultsError, fn ->
        Workflows.get_edge!(edge.id)
      end
    end
  end

  describe "change_edge/2" do
    test "returns a changeset" do
      edge = insert(:edge)
      changeset = Workflows.change_edge(edge, %{label: "new"})
      assert %Ecto.Changeset{} = changeset
    end
  end

  ## Triggers

  describe "list_triggers/1" do
    test "returns triggers for the given workflow" do
      workflow = insert(:workflow)
      trigger = insert(:trigger, workflow: workflow)

      result = Workflows.list_triggers(workflow)
      assert length(result) == 1
      assert hd(result).id == trigger.id
    end
  end

  describe "get_trigger!/1" do
    test "returns the trigger with the given id" do
      trigger = insert(:trigger)
      fetched = Workflows.get_trigger!(trigger.id)
      assert fetched.id == trigger.id
    end
  end

  describe "get_trigger_by_webhook_token/1" do
    test "returns trigger by webhook token" do
      workflow = insert(:workflow)
      # Use context function to go through changeset (auto-generates webhook_token)
      {:ok, trigger} = Workflows.create_trigger(workflow, %{type: "webhook", config: %{}})
      assert trigger.webhook_token != nil

      fetched = Workflows.get_trigger_by_webhook_token(trigger.webhook_token)
      assert fetched.id == trigger.id
    end

    test "returns nil for non-existent token" do
      assert is_nil(Workflows.get_trigger_by_webhook_token("nonexistent"))
    end
  end

  describe "list_triggers_by_type/1" do
    test "returns enabled triggers of the given type" do
      workflow = insert(:workflow)
      insert(:trigger, workflow: workflow, type: "webhook", enabled: true)
      insert(:trigger, workflow: workflow, type: "schedule", enabled: true)
      insert(:trigger, workflow: workflow, type: "webhook", enabled: false)

      result = Workflows.list_triggers_by_type("webhook")
      assert length(result) == 1
    end
  end

  describe "create_trigger/2" do
    test "creates a trigger" do
      workflow = insert(:workflow)
      attrs = %{type: "webhook", config: %{}, enabled: true}

      assert {:ok, %Trigger{} = trigger} = Workflows.create_trigger(workflow, attrs)
      assert trigger.type == "webhook"
      assert trigger.workflow_id == workflow.id
      assert trigger.webhook_token != nil
    end
  end

  describe "update_trigger/2" do
    test "updates an existing trigger" do
      trigger = insert(:trigger)
      assert {:ok, updated} = Workflows.update_trigger(trigger, %{enabled: false})
      assert updated.enabled == false
    end
  end

  describe "enable_trigger/1" do
    test "enables a trigger" do
      trigger = insert(:trigger, enabled: false, type: "schedule")
      assert {:ok, enabled} = Workflows.enable_trigger(trigger)
      assert enabled.enabled == true
    end
  end

  describe "disable_trigger/1" do
    test "disables a trigger" do
      trigger = insert(:trigger, enabled: true)
      assert {:ok, disabled} = Workflows.disable_trigger(trigger)
      assert disabled.enabled == false
    end
  end

  describe "delete_trigger/1" do
    test "deletes a trigger" do
      trigger = insert(:trigger)
      assert {:ok, %Trigger{}} = Workflows.delete_trigger(trigger)

      assert_raise Ecto.NoResultsError, fn ->
        Workflows.get_trigger!(trigger.id)
      end
    end
  end

  describe "change_trigger/2" do
    test "returns a changeset" do
      trigger = insert(:trigger)
      changeset = Workflows.change_trigger(trigger, %{enabled: false})
      assert %Ecto.Changeset{} = changeset
    end
  end

  ## Workflow Versions

  describe "create_version_snapshot/2 and list_versions/1" do
    test "creates a version snapshot and lists versions" do
      workflow = insert(:workflow)
      insert(:node, workflow: workflow)

      assert {:ok, %WorkflowVersion{} = version} =
               Workflows.create_version_snapshot(workflow, summary: "Initial version")

      assert version.version_number == 1
      assert version.change_summary == "Initial version"
      assert version.snapshot["name"] == workflow.name

      versions = Workflows.list_versions(workflow)
      assert length(versions) == 1
    end

    test "auto-increments version number" do
      workflow = insert(:workflow)
      {:ok, v1} = Workflows.create_version_snapshot(workflow)
      {:ok, v2} = Workflows.create_version_snapshot(workflow)

      assert v1.version_number == 1
      assert v2.version_number == 2
    end
  end

  describe "get_version!/1" do
    test "returns the version with the given id" do
      workflow = insert(:workflow)
      {:ok, version} = Workflows.create_version_snapshot(workflow)

      fetched = Workflows.get_version!(version.id)
      assert fetched.id == version.id
    end
  end

  describe "delete_old_versions/2" do
    test "deletes versions beyond keep limit" do
      workflow = insert(:workflow)

      for _i <- 1..5 do
        Workflows.create_version_snapshot(workflow)
      end

      assert length(Workflows.list_versions(workflow)) == 5

      Workflows.delete_old_versions(workflow.id, keep: 2)

      remaining = Workflows.list_versions(workflow)
      assert length(remaining) == 2
      # Most recent versions kept
      assert hd(remaining).version_number == 5
    end
  end

  ## Workflow Graph Validation

  describe "validate_workflow_graph/1" do
    test "returns ok for valid graph with trigger node" do
      workflow = insert(:workflow)
      trigger_node = insert(:trigger_node, workflow: workflow)
      action_node = insert(:node, workflow: workflow)

      insert(:edge,
        workflow: workflow,
        source_node: trigger_node,
        target_node: action_node
      )

      assert {:ok, _workflow} = Workflows.validate_workflow_graph(workflow)
    end

    test "returns error when no trigger node exists" do
      workflow = insert(:workflow)
      insert(:node, workflow: workflow, type: "transform_data")

      assert {:error, errors} = Workflows.validate_workflow_graph(workflow)
      assert "Workflow must have at least one trigger node" in errors
    end

    test "returns error for disconnected non-trigger nodes" do
      workflow = insert(:workflow)
      insert(:trigger_node, workflow: workflow)
      insert(:node, workflow: workflow, type: "transform_data")

      assert {:error, errors} = Workflows.validate_workflow_graph(workflow)
      assert "Workflow has disconnected nodes" in errors
    end
  end

  ## Test Cases

  describe "list_test_cases/1" do
    test "returns test cases for a workflow" do
      workflow = insert(:workflow)

      {:ok, tc} =
        Workflows.create_test_case(workflow, %{
          name: "Test 1",
          input_data: %{"key" => "value"}
        })

      result = Workflows.list_test_cases(workflow)
      assert length(result) == 1
      assert hd(result).id == tc.id
    end
  end

  describe "create_test_case/2" do
    test "creates a test case with valid attrs" do
      workflow = insert(:workflow)
      attrs = %{name: "Happy Path", input_data: %{"msg" => "hello"}, description: "Test desc"}

      assert {:ok, %TestCase{} = tc} = Workflows.create_test_case(workflow, attrs)
      assert tc.name == "Happy Path"
      assert tc.input_data == %{"msg" => "hello"}
    end

    test "returns error when missing required fields" do
      workflow = insert(:workflow)
      assert {:error, changeset} = Workflows.create_test_case(workflow, %{})
      assert %{name: ["can't be blank"], input_data: ["can't be blank"]} = errors_on(changeset)
    end
  end

  describe "update_test_case/2" do
    test "updates an existing test case" do
      workflow = insert(:workflow)
      {:ok, tc} = Workflows.create_test_case(workflow, %{name: "Old", input_data: %{}})

      assert {:ok, updated} = Workflows.update_test_case(tc, %{name: "New"})
      assert updated.name == "New"
    end
  end

  describe "delete_test_case/1" do
    test "deletes a test case" do
      workflow = insert(:workflow)
      {:ok, tc} = Workflows.create_test_case(workflow, %{name: "Del", input_data: %{}})

      assert {:ok, %TestCase{}} = Workflows.delete_test_case(tc)

      assert_raise Ecto.NoResultsError, fn ->
        Workflows.get_test_case!(tc.id)
      end
    end
  end

  ## Version Comparison and Restore

  describe "compare_versions/2" do
    test "compares two version snapshots" do
      workflow = insert(:workflow)
      insert(:node, workflow: workflow, name: "Node A", type: "transform_data")
      {:ok, v1} = Workflows.create_version_snapshot(workflow, summary: "v1")

      # Add another node
      insert(:node, workflow: workflow, name: "Node B", type: "condition")
      {:ok, v2} = Workflows.create_version_snapshot(workflow, summary: "v2")

      diff = Workflows.compare_versions(v1.id, v2.id)
      assert is_map(diff)
    end
  end

  describe "diff_from_current/2" do
    test "diffs current workflow state from a version" do
      workflow = insert(:workflow)
      insert(:node, workflow: workflow, name: "Node A", type: "transform_data")
      {:ok, version} = Workflows.create_version_snapshot(workflow, summary: "snapshot")

      diff = Workflows.diff_from_current(workflow, version.id)
      assert is_map(diff)
    end
  end

  describe "restore_version/2" do
    test "restores workflow to a previous version" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, name: "Original")

      node1 = insert(:node, workflow: workflow, name: "Original Node", type: "transform_data")

      # Create a version snapshot
      {:ok, version} = Workflows.create_version_snapshot(workflow, summary: "v1 snapshot")

      # Modify the workflow (add another node)
      insert(:node, workflow: workflow, name: "New Node", type: "condition")

      # Restore to version
      result = Workflows.restore_version(workflow, version.id)
      assert {:ok, restored_workflow} = result
      assert restored_workflow.name == "Original"
    end
  end

  describe "save_workflow_graph/3" do
    test "saves nodes and edges from raw data" do
      workflow = insert(:workflow)

      node_a_id = Ecto.UUID.generate()
      node_b_id = Ecto.UUID.generate()

      nodes_data = [
        %{
          "id" => node_a_id,
          "type" => "trigger_webhook",
          "name" => "Trigger",
          "position_x" => 0,
          "position_y" => 0,
          "config" => %{}
        },
        %{
          "id" => node_b_id,
          "type" => "transform_data",
          "name" => "Transform",
          "position_x" => 200,
          "position_y" => 100,
          "config" => %{}
        }
      ]

      edges_data = [
        %{
          "source" => node_a_id,
          "target" => node_b_id,
          "source_handle" => "output",
          "target_handle" => "input"
        }
      ]

      assert {:ok, saved} = Workflows.save_workflow_graph(workflow, nodes_data, edges_data)
      assert length(saved.nodes) == 2
      assert length(saved.edges) == 1
    end
  end

  describe "list_triggers_by_integration/1" do
    test "returns triggers associated with a specific integration" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org)
      integration = insert(:integration, organization: org)

      trigger =
        insert(:trigger,
          workflow: workflow,
          type: "webhook",
          config: %{"integration_id" => integration.id}
        )

      result = Workflows.list_triggers_by_integration(integration.id)
      # The trigger should be in the result set
      ids = Enum.map(result, & &1.id)
      assert trigger.id in ids
    end
  end

  describe "get_trigger_by_email_address/1" do
    test "returns nil when no trigger matches" do
      assert is_nil(Workflows.get_trigger_by_email_address("nobody@example.com"))
    end
  end

  describe "subscribe/1" do
    test "subscribes to workflow PubSub topic" do
      workflow = insert(:workflow)
      assert :ok = Workflows.subscribe(workflow.id)
    end
  end

  ## Clone Workflow

  describe "clone_workflow/3" do
    test "clones from a template map with nodes and edges" do
      org = insert(:organization)

      node_a_id = Ecto.UUID.generate()
      node_b_id = Ecto.UUID.generate()

      template = %{
        name: "Template Workflow",
        description: "A template",
        nodes: [
          %{
            id: node_a_id,
            type: "trigger_webhook",
            name: "Trigger",
            position_x: 0,
            position_y: 0,
            config: %{}
          },
          %{
            id: node_b_id,
            type: "transform_data",
            name: "Transform",
            position_x: 200,
            position_y: 100,
            config: %{}
          }
        ],
        edges: [
          %{
            source_node_id: node_a_id,
            target_node_id: node_b_id,
            source_handle: "output",
            target_handle: "input"
          }
        ]
      }

      assert {:ok, %Workflow{} = cloned} = Workflows.clone_workflow(org, template)

      assert cloned.name == "Template Workflow"
      assert cloned.organization_id == org.id
      assert length(cloned.nodes) == 2
      assert length(cloned.edges) == 1
      # Nodes get new UUIDs
      cloned_node_ids = Enum.map(cloned.nodes, & &1.id) |> MapSet.new()
      refute MapSet.member?(cloned_node_ids, node_a_id)
      refute MapSet.member?(cloned_node_ids, node_b_id)
    end
  end
end
