defmodule Agentic.Workflows.ExecutorTest do
  use Agentic.DataCase, async: true

  alias Agentic.Workflows.Executor
  alias Agentic.WorkflowsFixtures

  describe "execute/2" do
    setup do
      org = insert(:organization)
      %{org: org}
    end

    test "executes simple linear workflow from start to finish", %{org: org} do
      workflow = insert(:workflow, organization: org)

      trigger = insert(:trigger_node, workflow: workflow, position_x: 100.0)

      transform =
        insert(:node,
          workflow: workflow,
          name: "Transform",
          type: "transform_data",
          position_x: 300.0,
          config: %{
            "input_mapping" => %{"msg" => "message"},
            "output_mapping" => %{"result" => "msg"}
          }
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: transform)

      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow, %{input: %{"message" => "hello world"}})

      assert {:ok, context} = result
      assert is_map(context)
      # Transform node output should be in context
      assert Map.has_key?(context, transform.id)
    end

    test "collects trace when trace: true option is passed", %{org: org} do
      workflow = insert(:workflow, organization: org)

      trigger = insert(:trigger_node, workflow: workflow, name: "Webhook Trigger")

      transform =
        insert(:node,
          workflow: workflow,
          name: "Data Transform",
          type: "transform_data",
          position_x: 300.0,
          config: %{}
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: transform)

      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow, %{input: %{"data" => "test"}, trace: true})

      assert {:ok, %{result: _context, trace: trace}} = result
      assert is_list(trace)
      assert length(trace) == 2

      # Trace entries are tuples: {node_id, node_name, status, output}
      node_names = Enum.map(trace, fn {_id, name, _status, _output} -> name end)
      assert "Webhook Trigger" in node_names
      assert "Data Transform" in node_names

      # All nodes should have :ok status
      statuses = Enum.map(trace, fn {_id, _name, status, _output} -> status end)
      assert Enum.all?(statuses, &(&1 == :ok))
    end

    test "dry_run mode simulates external HTTP node", %{org: org} do
      {:ok, workflow} = WorkflowsFixtures.workflow_with_http_node(org)

      result = Executor.execute(workflow, %{input: %{"message" => "test"}, dry_run: true})

      assert {:ok, context} = result

      # Find the HTTP request node output
      http_node = Enum.find(workflow.nodes, &(&1.type == "http_request"))
      http_output = context[http_node.id]

      assert http_output.simulated == true
      assert http_output.would_call == "https://api.example.com/submit"
      assert http_output.method == "POST"
      assert http_output.message =~ "simulated"
    end

    test "dry_run mode simulates external action nodes", %{org: org} do
      workflow = insert(:workflow, organization: org)

      trigger = insert(:trigger_node, workflow: workflow)

      sms_node =
        insert(:node,
          workflow: workflow,
          name: "Send SMS",
          type: "send_sms",
          config: %{
            "to" => "+1234567890",
            "body" => "Hello from workflow"
          }
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: sms_node)

      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow, %{input: %{}, dry_run: true})

      assert {:ok, context} = result
      sms_output = context[sms_node.id]

      assert sms_output.simulated == true
      assert sms_output.would_send_to == "+1234567890"
      assert sms_output.message_preview =~ "Hello from workflow"
    end

    test "returns error when node execution fails", %{org: org} do
      {:ok, workflow} = WorkflowsFixtures.workflow_that_fails(org)

      result = Executor.execute(workflow, %{input: %{}})

      assert {:error, message} = result
      assert is_binary(message)
    end

    test "follows true conditional edge when condition is true", %{org: org} do
      workflow = insert(:workflow, organization: org)

      trigger = insert(:trigger_node, workflow: workflow)

      condition =
        insert(:condition_node,
          workflow: workflow,
          config: %{
            "field" => "value",
            "operator" => ">",
            "value" => "10"
          }
        )

      true_node =
        insert(:node,
          workflow: workflow,
          name: "True Path",
          type: "transform_data",
          config: %{}
        )

      false_node =
        insert(:node,
          workflow: workflow,
          name: "False Path",
          type: "transform_data",
          config: %{}
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: condition)

      insert(:edge,
        workflow: workflow,
        source_node: condition,
        target_node: true_node,
        condition: %{"type" => "boolean_result", "expected" => true}
      )

      insert(:edge,
        workflow: workflow,
        source_node: condition,
        target_node: false_node,
        condition: %{"type" => "boolean_result", "expected" => false}
      )

      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      # Test with value > 10 (should follow true path)
      {:ok, context} = Executor.execute(workflow, %{input: %{"value" => 15}})
      assert Map.has_key?(context, true_node.id)
      refute Map.has_key?(context, false_node.id)
    end

    test "follows false conditional edge when condition is false", %{org: org} do
      workflow = insert(:workflow, organization: org)

      trigger = insert(:trigger_node, workflow: workflow)

      condition =
        insert(:condition_node,
          workflow: workflow,
          config: %{
            "field" => "value",
            "operator" => ">",
            "value" => "10"
          }
        )

      true_node =
        insert(:node,
          workflow: workflow,
          name: "True Path",
          type: "transform_data",
          config: %{}
        )

      false_node =
        insert(:node,
          workflow: workflow,
          name: "False Path",
          type: "transform_data",
          config: %{}
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: condition)

      insert(:edge,
        workflow: workflow,
        source_node: condition,
        target_node: true_node,
        condition: %{"type" => "boolean_result", "expected" => true}
      )

      insert(:edge,
        workflow: workflow,
        source_node: condition,
        target_node: false_node,
        condition: %{"type" => "boolean_result", "expected" => false}
      )

      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      # Test with value <= 10 (should follow false path)
      {:ok, context} = Executor.execute(workflow, %{input: %{"value" => 5}})
      refute Map.has_key?(context, true_node.id)
      assert Map.has_key?(context, false_node.id)
    end

    test "processes loop items individually", %{org: org} do
      {:ok, workflow} = WorkflowsFixtures.workflow_with_loop(org)

      items = [%{"name" => "a"}, %{"name" => "b"}, %{"name" => "c"}]
      result = Executor.execute(workflow, %{input: %{"items" => items}})

      assert {:ok, context} = result

      # Find loop node output
      loop_node = Enum.find(workflow.nodes, &(&1.type == "loop"))
      loop_output = context[loop_node.id]

      assert loop_output.completed == true
      assert loop_output.item_count == 3
      assert length(loop_output.results) == 3
    end

    test "loop with empty items executes zero iterations", %{org: org} do
      {:ok, workflow} = WorkflowsFixtures.workflow_with_loop(org)

      result = Executor.execute(workflow, %{input: %{"items" => []}})

      assert {:ok, context} = result

      loop_node = Enum.find(workflow.nodes, &(&1.type == "loop"))
      loop_output = context[loop_node.id]

      assert loop_output.item_count == 0
      assert loop_output.results == []
    end

    test "merge synchronizes parallel branches", %{org: org} do
      {:ok, workflow} = WorkflowsFixtures.workflow_with_merge(org)

      result = Executor.execute(workflow, %{input: %{"x" => 1, "y" => 2}})

      assert {:ok, context} = result

      # Find merge node output
      merge_node = Enum.find(workflow.nodes, &(&1.type == "merge"))
      merge_output = context[merge_node.id]

      assert merge_output.merged == true
      assert merge_output.branch_count == 2
      # Result should contain merged outputs from both branches
      assert is_map(merge_output.result)
    end

    test "trace mode captures node execution order", %{org: org} do
      workflow = insert(:workflow, organization: org)

      trigger = insert(:trigger_node, workflow: workflow, name: "Step 1")

      step2 =
        insert(:node, workflow: workflow, name: "Step 2", type: "transform_data", config: %{})

      step3 =
        insert(:node, workflow: workflow, name: "Step 3", type: "transform_data", config: %{})

      insert(:edge, workflow: workflow, source_node: trigger, target_node: step2)
      insert(:edge, workflow: workflow, source_node: step2, target_node: step3)

      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      {:ok, %{trace: trace}} = Executor.execute(workflow, %{input: %{}, trace: true})

      node_names = Enum.map(trace, fn {_id, name, _status, _output} -> name end)

      # Execution order should be preserved
      assert Enum.at(node_names, 0) == "Step 1"
      assert Enum.at(node_names, 1) == "Step 2"
      assert Enum.at(node_names, 2) == "Step 3"
    end

    test "executes workflow without input data", %{org: org} do
      workflow = insert(:workflow, organization: org)
      trigger = insert(:trigger_node, workflow: workflow)
      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow)

      assert {:ok, context} = result
      assert Map.has_key?(context, trigger.id)
    end

    test "dry_run simulates MCP tool calls", %{org: org} do
      workflow = insert(:workflow, organization: org)

      trigger = insert(:trigger_node, workflow: workflow)

      mcp_node =
        insert(:node,
          workflow: workflow,
          name: "MCP Tool",
          type: "mcp_tool",
          config: %{
            "tool_name" => "search_files",
            "arguments" => "{\"query\": \"test\"}"
          }
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: mcp_node)

      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow, %{input: %{}, dry_run: true})

      assert {:ok, context} = result
      mcp_output = context[mcp_node.id]

      assert mcp_output.simulated == true
      assert mcp_output.would_call_tool == "search_files"
    end

    test "dry_run simulates Slack message send", %{org: org} do
      workflow = insert(:workflow, organization: org)

      trigger = insert(:trigger_node, workflow: workflow)

      slack_node =
        insert(:node,
          workflow: workflow,
          name: "Send Slack",
          type: "send_slack",
          config: %{
            "channel" => "#general",
            "text" => "Test message"
          }
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: slack_node)

      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow, %{input: %{}, dry_run: true})

      assert {:ok, context} = result
      slack_output = context[slack_node.id]

      assert slack_output.simulated == true
      assert slack_output.would_post_to == "#general"
    end

    test "dry_run simulates WhatsApp message send", %{org: org} do
      workflow = insert(:workflow, organization: org)

      trigger = insert(:trigger_node, workflow: workflow)

      whatsapp_node =
        insert(:node,
          workflow: workflow,
          name: "Send WhatsApp",
          type: "send_whatsapp",
          config: %{
            "to" => "+1234567890",
            "message" => "Hello from workflow"
          }
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: whatsapp_node)

      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow, %{input: %{}, dry_run: true})

      assert {:ok, context} = result
      whatsapp_output = context[whatsapp_node.id]

      assert whatsapp_output.simulated == true
      assert whatsapp_output.would_send_to == "+1234567890"
    end

    test "dry_run simulates email send", %{org: org} do
      workflow = insert(:workflow, organization: org)
      trigger = insert(:trigger_node, workflow: workflow)

      email_node =
        insert(:node,
          workflow: workflow,
          name: "Send Email",
          type: "send_email",
          config: %{"to" => "user@example.com", "subject" => "Test Subject"}
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: email_node)
      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow, %{input: %{}, dry_run: true})

      assert {:ok, context} = result
      email_output = context[email_node.id]
      assert email_output.simulated == true
      assert email_output.would_email == "user@example.com"
      assert email_output.subject == "Test Subject"
    end

    test "dry_run simulates payment link creation", %{org: org} do
      workflow = insert(:workflow, organization: org)
      trigger = insert(:trigger_node, workflow: workflow)

      payment_node =
        insert(:node,
          workflow: workflow,
          name: "Payment Link",
          type: "create_payment_link",
          config: %{"amount" => "1000"}
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: payment_node)
      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow, %{input: %{}, dry_run: true})

      assert {:ok, context} = result
      payment_output = context[payment_node.id]
      assert payment_output.simulated == true
      assert payment_output.would_create == "Stripe Payment Link"
    end

    test "dry_run with template rendering", %{org: org} do
      workflow = insert(:workflow, organization: org)
      trigger = insert(:trigger_node, workflow: workflow)

      http_node =
        insert(:node,
          workflow: workflow,
          name: "HTTP",
          type: "http_request",
          config: %{"url" => "https://api.example.com/users/{{user_id}}", "method" => "GET"}
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: http_node)
      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      result = Executor.execute(workflow, %{input: %{"user_id" => "42"}, dry_run: true})

      assert {:ok, context} = result
      http_output = context[http_node.id]
      assert http_output.would_call =~ "42"
    end

    test "merge with trace mode captures all branches", %{org: org} do
      {:ok, workflow} = WorkflowsFixtures.workflow_with_merge(org)

      result = Executor.execute(workflow, %{input: %{"x" => 1, "y" => 2}, trace: true})

      assert {:ok, %{result: _context, trace: trace}} = result
      assert is_list(trace)
      # Should have trace entries for trigger, both branches, and merge
      assert length(trace) >= 4
    end

    test "loop with trace mode captures iteration traces", %{org: org} do
      {:ok, workflow} = WorkflowsFixtures.workflow_with_loop(org)

      items = [%{"name" => "a"}, %{"name" => "b"}]
      result = Executor.execute(workflow, %{input: %{"items" => items}, trace: true})

      assert {:ok, %{result: _context, trace: trace}} = result
      assert is_list(trace)
      # Should have trace entries for trigger, loop, and iteration bodies
      assert length(trace) >= 3
    end

    test "switch node routes to matching branch", %{org: org} do
      workflow = insert(:workflow, organization: org)
      trigger = insert(:trigger_node, workflow: workflow)

      switch_node =
        insert(:node,
          workflow: workflow,
          name: "Switch",
          type: "switch",
          config: %{
            "field" => "category",
            "cases" => [
              %{"value" => "urgent", "operator" => "==", "branch" => "urgent_branch"},
              %{"value" => "normal", "operator" => "==", "branch" => "normal_branch"}
            ],
            "multi_match" => false
          }
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: switch_node)
      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      {:ok, context} = Executor.execute(workflow, %{input: %{"category" => "urgent"}})
      switch_output = context[switch_node.id]
      assert "urgent_branch" in switch_output.matched_branches
    end

    test "handles parse_json node", %{org: org} do
      workflow = insert(:workflow, organization: org)
      trigger = insert(:trigger_node, workflow: workflow)

      parse_node =
        insert(:node,
          workflow: workflow,
          name: "Parse",
          type: "parse_json",
          config: %{"json_path" => "$.name", "source_field" => "data"}
        )

      insert(:edge, workflow: workflow, source_node: trigger, target_node: parse_node)
      workflow = Agentic.Repo.preload(workflow, [:nodes, :edges])

      {:ok, context} =
        Executor.execute(workflow, %{
          input: %{"data" => %{"name" => "John", "age" => 30}}
        })

      parse_output = context[parse_node.id]
      assert parse_output.result == "John"
    end
  end
end
