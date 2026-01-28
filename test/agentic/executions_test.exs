defmodule Agentic.ExecutionsTest do
  use Agentic.DataCase, async: true

  import Agentic.Factory

  alias Agentic.Executions
  alias Agentic.Executions.WorkflowExecution

  setup do
    org = insert(:organization)
    workflow = insert(:workflow, organization: org)
    %{org: org, workflow: workflow}
  end

  ## Workflow Executions

  describe "list_executions/1" do
    test "returns executions for an organization", %{org: org, workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)
      other_org = insert(:organization)
      other_wf = insert(:workflow, organization: other_org)
      {:ok, _other} = Executions.create_execution(other_wf)

      result = Executions.list_executions(org)

      assert length(result) == 1
      assert hd(result).id == execution.id
    end

    test "returns multiple executions", %{org: org, workflow: workflow} do
      {:ok, _first} = Executions.create_execution(workflow, %{status: "completed"})
      {:ok, _second} = Executions.create_execution(workflow, %{status: "pending"})

      result = Executions.list_executions(org)

      assert length(result) == 2
    end

    test "filters by status", %{org: org, workflow: workflow} do
      {:ok, _pending} = Executions.create_execution(workflow, %{status: "pending"})
      {:ok, completed} = Executions.create_execution(workflow, %{status: "completed"})

      result = Executions.list_executions(org, status: "completed")

      assert length(result) == 1
      assert hd(result).id == completed.id
    end

    test "filters by workflow_id", %{org: org, workflow: workflow} do
      other_wf = insert(:workflow, organization: org)
      {:ok, exec1} = Executions.create_execution(workflow)
      {:ok, _exec2} = Executions.create_execution(other_wf)

      result = Executions.list_executions(org, workflow_id: workflow.id)

      assert length(result) == 1
      assert hd(result).id == exec1.id
    end

    test "respects limit option", %{org: org, workflow: workflow} do
      for _ <- 1..5, do: Executions.create_execution(workflow)

      result = Executions.list_executions(org, limit: 2)

      assert length(result) == 2
    end

    test "returns empty list when org has no executions", %{org: org} do
      assert Executions.list_executions(org) == []
    end
  end

  describe "list_workflow_executions/2" do
    test "returns executions for a specific workflow", %{org: org, workflow: workflow} do
      {:ok, exec} = Executions.create_execution(workflow)
      other_wf = insert(:workflow, organization: org)
      {:ok, _other} = Executions.create_execution(other_wf)

      result = Executions.list_workflow_executions(workflow)

      assert length(result) == 1
      assert hd(result).id == exec.id
    end

    test "respects limit option", %{workflow: workflow} do
      for _ <- 1..5, do: Executions.create_execution(workflow)

      result = Executions.list_workflow_executions(workflow, limit: 3)

      assert length(result) == 3
    end
  end

  describe "get_execution!/1" do
    test "returns execution by id", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      result = Executions.get_execution!(execution.id)

      assert result.id == execution.id
    end

    test "raises on missing id" do
      assert_raise Ecto.NoResultsError, fn ->
        Executions.get_execution!(Ecto.UUID.generate())
      end
    end
  end

  describe "get_execution_with_details!/1" do
    test "returns execution with preloaded associations", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      result = Executions.get_execution_with_details!(execution.id)

      assert result.id == execution.id
      assert result.workflow != nil
      assert result.node_executions == []
    end
  end

  describe "create_execution/2" do
    test "creates execution with default status", %{workflow: workflow} do
      assert {:ok, execution} = Executions.create_execution(workflow)

      assert execution.status == "pending"
      assert execution.workflow_id == workflow.id
      assert execution.organization_id == workflow.organization_id
    end

    test "creates execution with custom attrs", %{workflow: workflow} do
      attrs = %{
        status: "running",
        trigger_data: %{"source" => "webhook"},
        context: %{"key" => "value"}
      }

      assert {:ok, execution} = Executions.create_execution(workflow, attrs)

      assert execution.status == "running"
      assert execution.trigger_data == %{"source" => "webhook"}
      assert execution.context == %{"key" => "value"}
    end
  end

  describe "start_execution/1" do
    test "marks execution as running with started_at", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      assert {:ok, started} = Executions.start_execution(execution)

      assert started.status == "running"
      assert started.started_at != nil
    end
  end

  describe "complete_execution/2" do
    test "marks execution as completed with result", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      result_data = %{"output" => "success"}
      assert {:ok, completed} = Executions.complete_execution(execution, result_data)

      assert completed.status == "completed"
      assert completed.result == result_data
      assert completed.completed_at != nil
    end

    test "marks execution as completed without result", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      assert {:ok, completed} = Executions.complete_execution(execution)

      assert completed.status == "completed"
      assert completed.result == %{}
    end
  end

  describe "fail_execution/2" do
    test "marks execution as failed with error", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      assert {:ok, failed} = Executions.fail_execution(execution, "Something went wrong")

      assert failed.status == "failed"
      assert failed.error == "Something went wrong"
      assert failed.completed_at != nil
    end
  end

  describe "cancel_execution/1" do
    test "marks execution as cancelled", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      assert {:ok, cancelled} = Executions.cancel_execution(execution)

      assert cancelled.status == "cancelled"
      assert cancelled.completed_at != nil
    end
  end

  describe "update_execution/2" do
    test "updates execution attributes", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      assert {:ok, updated} = Executions.update_execution(execution, %{status: "running"})

      assert updated.status == "running"
    end
  end

  describe "update_context/2" do
    test "merges context updates", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow, %{context: %{"a" => 1}})

      assert {:ok, updated} = Executions.update_context(execution, %{"b" => 2})

      assert updated.context == %{"a" => 1, "b" => 2}
    end

    test "handles nil initial context", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      assert {:ok, updated} = Executions.update_context(execution, %{"key" => "value"})

      assert updated.context == %{"key" => "value"}
    end
  end

  describe "delete_execution/1" do
    test "deletes execution", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      assert {:ok, _deleted} = Executions.delete_execution(execution)

      assert_raise Ecto.NoResultsError, fn ->
        Executions.get_execution!(execution.id)
      end
    end
  end

  describe "change_execution/2" do
    test "returns changeset", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      assert %Ecto.Changeset{} = Executions.change_execution(execution)
    end

    test "returns changeset with attrs", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      changeset = Executions.change_execution(execution, %{status: "running"})

      assert changeset.changes.status == "running"
    end
  end

  ## Node Executions

  describe "node execution CRUD" do
    setup %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)
      node = insert(:node, workflow: workflow)
      %{execution: execution, node: node}
    end

    test "create_node_execution/3 creates a node execution", %{execution: execution, node: node} do
      assert {:ok, node_exec} =
               Executions.create_node_execution(execution, node.id, %{"input" => "data"})

      assert node_exec.execution_id == execution.id
      assert node_exec.node_id == node.id
      assert node_exec.input == %{"input" => "data"}
      assert node_exec.status == "pending"
    end

    test "list_node_executions/1 returns node executions for an execution", %{
      execution: execution,
      node: node
    } do
      {:ok, _ne} = Executions.create_node_execution(execution, node.id)

      result = Executions.list_node_executions(execution)

      assert length(result) == 1
    end

    test "get_node_execution!/1 returns node execution by id", %{execution: execution, node: node} do
      {:ok, ne} = Executions.create_node_execution(execution, node.id)

      result = Executions.get_node_execution!(ne.id)

      assert result.id == ne.id
    end

    test "start_node_execution/1 marks as running", %{execution: execution, node: node} do
      {:ok, ne} = Executions.create_node_execution(execution, node.id)

      assert {:ok, started} = Executions.start_node_execution(ne)

      assert started.status == "running"
      assert started.started_at != nil
    end

    test "complete_node_execution/2 marks as completed with output", %{
      execution: execution,
      node: node
    } do
      {:ok, ne} = Executions.create_node_execution(execution, node.id)

      assert {:ok, completed} = Executions.complete_node_execution(ne, %{"result" => "ok"})

      assert completed.status == "completed"
      assert completed.output == %{"result" => "ok"}
      assert completed.completed_at != nil
    end

    test "fail_node_execution/2 marks as failed with error", %{execution: execution, node: node} do
      {:ok, ne} = Executions.create_node_execution(execution, node.id)

      assert {:ok, failed} = Executions.fail_node_execution(ne, "Node error")

      assert failed.status == "failed"
      assert failed.error == "Node error"
      assert failed.completed_at != nil
    end

    test "skip_node_execution/1 marks as skipped", %{execution: execution, node: node} do
      {:ok, ne} = Executions.create_node_execution(execution, node.id)

      assert {:ok, skipped} = Executions.skip_node_execution(ne)

      assert skipped.status == "skipped"
      assert skipped.completed_at != nil
    end

    test "update_node_execution/2 updates attributes", %{execution: execution, node: node} do
      {:ok, ne} = Executions.create_node_execution(execution, node.id)

      assert {:ok, updated} = Executions.update_node_execution(ne, %{status: "running"})

      assert updated.status == "running"
    end

    test "delete_node_execution/1 deletes node execution", %{execution: execution, node: node} do
      {:ok, ne} = Executions.create_node_execution(execution, node.id)

      assert {:ok, _deleted} = Executions.delete_node_execution(ne)

      assert_raise Ecto.NoResultsError, fn ->
        Executions.get_node_execution!(ne.id)
      end
    end
  end

  ## Statistics

  describe "get_execution_stats/2" do
    test "returns stats with counts by status", %{org: org, workflow: workflow} do
      {:ok, _} = Executions.create_execution(workflow, %{status: "completed"})
      {:ok, _} = Executions.create_execution(workflow, %{status: "completed"})
      {:ok, _} = Executions.create_execution(workflow, %{status: "failed"})
      {:ok, _} = Executions.create_execution(workflow, %{status: "running"})
      {:ok, _} = Executions.create_execution(workflow, %{status: "pending"})

      stats = Executions.get_execution_stats(org)

      assert stats.total == 5
      assert stats.completed == 2
      assert stats.failed == 1
      assert stats.running == 1
      assert stats.pending == 1
    end

    test "returns zero counts when no executions", %{org: org} do
      stats = Executions.get_execution_stats(org)

      assert stats.total == 0
      assert stats.completed == 0
      assert stats.failed == 0
      assert stats.running == 0
      assert stats.pending == 0
    end

    test "excludes executions from other orgs", %{org: org, workflow: workflow} do
      {:ok, _} = Executions.create_execution(workflow, %{status: "completed"})

      other_org = insert(:organization)
      other_wf = insert(:workflow, organization: other_org)
      {:ok, _} = Executions.create_execution(other_wf, %{status: "completed"})

      stats = Executions.get_execution_stats(org)

      assert stats.total == 1
      assert stats.completed == 1
    end
  end

  ## PubSub

  describe "subscribe/1" do
    test "subscribes to execution updates", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)

      assert :ok = Executions.subscribe(execution.id)
    end
  end

  describe "broadcast on update" do
    test "broadcasts execution_updated on update_execution", %{workflow: workflow} do
      {:ok, execution} = Executions.create_execution(workflow)
      Executions.subscribe(execution.id)

      {:ok, _updated} = Executions.update_execution(execution, %{status: "running"})

      assert_receive {:execution_updated, %WorkflowExecution{status: "running"}}
    end
  end
end
