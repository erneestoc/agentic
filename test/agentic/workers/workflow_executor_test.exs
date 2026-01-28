defmodule Agentic.Workers.WorkflowExecutorTest do
  use Agentic.DataCase, async: false

  import Agentic.Factory

  alias Agentic.Workers.WorkflowExecutor
  alias Agentic.Executions

  describe "perform/1" do
    test "executes a simple trigger -> transform_data workflow to completion" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      transform_node =
        insert(:node,
          workflow: workflow,
          name: "Transform",
          type: "transform_data",
          position_x: 300.0,
          position_y: 100.0,
          config: %{"expression" => "{processed: true}"}
        )

      insert(:edge, workflow: workflow, source_node: trigger_node, target_node: transform_node)

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"message" => "hello"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end

    test "skips execution that is already in non-pending status" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org)

      insert(:trigger_node, workflow: workflow)

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "completed",
          trigger_data: %{}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      # Status should remain completed (not re-run)
      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end

    test "raises when execution_id does not exist" do
      fake_id = Ecto.UUID.generate()
      job = %Oban.Job{args: %{"execution_id" => fake_id}}

      assert_raise Ecto.NoResultsError, fn ->
        WorkflowExecutor.perform(job)
      end
    end

    test "marks execution as failed when a node processor raises" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      # ai_prompt with missing credential will fail
      failing_node =
        insert(:node,
          workflow: workflow,
          name: "Failing AI",
          type: "ai_prompt",
          position_x: 300.0,
          position_y: 100.0,
          config: %{
            "prompt" => "test",
            "credential_id" => Ecto.UUID.generate()
          }
        )

      insert(:edge, workflow: workflow, source_node: trigger_node, target_node: failing_node)

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"message" => "test"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert {:error, _} = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "failed"
      assert updated.error != nil
    end

    test "executes workflow with trigger-only (no successor nodes)" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"data" => "value"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end
  end
end
