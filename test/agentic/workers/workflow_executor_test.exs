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

    test "executes multi-step workflow: trigger -> condition -> transform" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      condition_node =
        insert(:node,
          workflow: workflow,
          name: "Check Value",
          type: "condition",
          position_x: 300.0,
          position_y: 100.0,
          config: %{"field" => "message", "operator" => "exists"}
        )

      transform_node =
        insert(:node,
          workflow: workflow,
          name: "Transform",
          type: "transform_data",
          position_x: 500.0,
          position_y: 100.0,
          config: %{"expression" => "{result: 'done'}"}
        )

      insert(:edge, workflow: workflow, source_node: trigger_node, target_node: condition_node)

      insert(:edge,
        workflow: workflow,
        source_node: condition_node,
        target_node: transform_node,
        condition: %{"type" => "boolean_result", "expected" => true}
      )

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

    test "executes workflow with parse_json node" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      parse_node =
        insert(:node,
          workflow: workflow,
          name: "Parse JSON",
          type: "parse_json",
          position_x: 300.0,
          position_y: 100.0,
          config: %{"json_path" => "$.raw", "source_field" => ""}
        )

      insert(:edge, workflow: workflow, source_node: trigger_node, target_node: parse_node)

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"raw" => "{\"key\": \"value\"}"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end

    test "executes workflow with switch node" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      switch_node =
        insert(:node,
          workflow: workflow,
          name: "Switch",
          type: "switch",
          position_x: 300.0,
          position_y: 100.0,
          config: %{
            "field" => "type",
            "cases" => [
              %{"value" => "order", "operator" => "==", "branch" => "order_branch"},
              %{"value" => "inquiry", "operator" => "==", "branch" => "inquiry_branch"}
            ],
            "multi_match" => false
          }
        )

      insert(:edge, workflow: workflow, source_node: trigger_node, target_node: switch_node)

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"type" => "order"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end

    test "executes loop node with simple items" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      loop_node =
        insert(:node,
          workflow: workflow,
          name: "Loop",
          type: "loop",
          position_x: 300.0,
          position_y: 100.0,
          config: %{
            "items_field" => "items",
            "item_variable" => "item",
            "index_variable" => "index"
          }
        )

      transform_node =
        insert(:node,
          workflow: workflow,
          name: "LoopBody",
          type: "transform_data",
          position_x: 500.0,
          position_y: 100.0,
          config: %{"expression" => "{processed: true}"}
        )

      insert(:edge, workflow: workflow, source_node: trigger_node, target_node: loop_node)
      insert(:edge, workflow: workflow, source_node: loop_node, target_node: transform_node)

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"items" => [1, 2, 3]}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end

    test "executes merge node that combines branches" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      transform_a =
        insert(:node,
          workflow: workflow,
          name: "Branch A",
          type: "transform_data",
          position_x: 300.0,
          position_y: 0.0,
          config: %{"expression" => "{branch: 'a'}"}
        )

      transform_b =
        insert(:node,
          workflow: workflow,
          name: "Branch B",
          type: "transform_data",
          position_x: 300.0,
          position_y: 200.0,
          config: %{"expression" => "{branch: 'b'}"}
        )

      merge_node =
        insert(:node,
          workflow: workflow,
          name: "Merge",
          type: "merge",
          position_x: 500.0,
          position_y: 100.0,
          config: %{"strategy" => "all"}
        )

      insert(:edge, workflow: workflow, source_node: trigger_node, target_node: transform_a)
      insert(:edge, workflow: workflow, source_node: trigger_node, target_node: transform_b)
      insert(:edge, workflow: workflow, source_node: transform_a, target_node: merge_node)
      insert(:edge, workflow: workflow, source_node: transform_b, target_node: merge_node)

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"data" => "test"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end

    test "handles edge condition: field_equals" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      transform_node =
        insert(:node,
          workflow: workflow,
          name: "Conditional Transform",
          type: "transform_data",
          position_x: 300.0,
          position_y: 100.0,
          config: %{"expression" => "{reached: true}"}
        )

      # Edge with field_equals condition
      insert(:edge,
        workflow: workflow,
        source_node: trigger_node,
        target_node: transform_node,
        condition: %{
          "type" => "field_equals",
          "field" => "category",
          "value" => "urgent"
        }
      )

      # Trigger data does NOT match condition - transform should be skipped
      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"category" => "normal"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end

    test "handles edge condition: field_contains" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      transform_node =
        insert(:node,
          workflow: workflow,
          name: "Contains Transform",
          type: "transform_data",
          position_x: 300.0,
          position_y: 100.0,
          config: %{"expression" => "{matched: true}"}
        )

      insert(:edge,
        workflow: workflow,
        source_node: trigger_node,
        target_node: transform_node,
        condition: %{
          "type" => "field_contains",
          "field" => "text",
          "value" => "hello"
        }
      )

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"text" => "say hello world"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end

    test "handles edge condition: output_truthy" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      transform_node =
        insert(:node,
          workflow: workflow,
          name: "Truthy Transform",
          type: "transform_data",
          position_x: 300.0,
          position_y: 100.0,
          config: %{"expression" => "{out: true}"}
        )

      insert(:edge,
        workflow: workflow,
        source_node: trigger_node,
        target_node: transform_node,
        condition: %{
          "type" => "output_truthy",
          "handle" => "data"
        }
      )

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"data" => "some value"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end

    test "handles edge condition: output_equals" do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      trigger_node =
        insert(:trigger_node, workflow: workflow, position_x: 100.0, position_y: 100.0)

      transform_node =
        insert(:node,
          workflow: workflow,
          name: "Equals Transform",
          type: "transform_data",
          position_x: 300.0,
          position_y: 100.0,
          config: %{"expression" => "{out: true}"}
        )

      insert(:edge,
        workflow: workflow,
        source_node: trigger_node,
        target_node: transform_node,
        condition: %{
          "type" => "output_equals",
          "handle" => "status",
          "value" => "active"
        }
      )

      {:ok, execution} =
        Executions.create_execution(workflow, %{
          status: "pending",
          trigger_data: %{"status" => "active"}
        })

      job = %Oban.Job{args: %{"execution_id" => execution.id}}
      assert :ok = WorkflowExecutor.perform(job)

      updated = Executions.get_execution!(execution.id)
      assert updated.status == "completed"
    end
  end
end
