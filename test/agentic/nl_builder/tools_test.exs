defmodule Agentic.NLBuilder.ToolsTest do
  use Agentic.DataCase, async: true

  alias Agentic.NLBuilder.Tools

  describe "discovery_tool_definitions/0" do
    test "returns list of tool definitions" do
      tools = Tools.discovery_tool_definitions()

      assert is_list(tools)
      assert length(tools) == 3

      # Verify each tool has required fields
      for tool <- tools do
        assert Map.has_key?(tool, :name)
        assert Map.has_key?(tool, :description)
        assert Map.has_key?(tool, :parameters)
      end

      # Verify specific tools exist
      tool_names = Enum.map(tools, & &1.name)
      assert "list_node_types" in tool_names
      assert "get_node_type_details" in tool_names
      assert "list_credentials" in tool_names
    end
  end

  describe "list_node_types/1" do
    test "returns all categories when no filter" do
      {:ok, result} = Tools.list_node_types(%{})

      assert Map.has_key?(result, :categories)
      categories = result.categories

      assert length(categories) == 5

      category_names = Enum.map(categories, & &1.category)
      assert "trigger" in category_names
      assert "ai" in category_names
      assert "logic" in category_names
      assert "transform" in category_names
      assert "action" in category_names
    end

    test "returns all categories when category is 'all'" do
      {:ok, result} = Tools.list_node_types(%{"category" => "all"})

      assert Map.has_key?(result, :categories)
    end

    test "filters by specific category" do
      {:ok, result} = Tools.list_node_types(%{"category" => "trigger"})

      assert result.category == "trigger"
      assert result.label == "Triggers"
      assert is_list(result.node_types)
      assert length(result.node_types) > 0

      # Verify node type structure
      [first_type | _] = result.node_types
      assert Map.has_key?(first_type, :id)
      assert Map.has_key?(first_type, :label)
      assert Map.has_key?(first_type, :description)
      assert Map.has_key?(first_type, :inputs)
      assert Map.has_key?(first_type, :outputs)
    end

    test "returns error for invalid category" do
      {:error, message} = Tools.list_node_types(%{"category" => "invalid"})

      assert message == "Invalid category: invalid"
    end
  end

  describe "get_node_type_details/1" do
    test "returns details for valid node type" do
      {:ok, result} = Tools.get_node_type_details(%{"node_type" => "trigger_webhook"})

      assert result.id == "trigger_webhook"
      assert result.label == "Webhook"
      assert result.category == "trigger"
      assert is_binary(result.description)
      assert is_list(result.inputs)
      assert is_list(result.outputs)
      assert is_list(result.config_schema)
      assert is_map(result.defaults)
    end

    test "config_schema includes field metadata" do
      {:ok, result} = Tools.get_node_type_details(%{"node_type" => "ai_prompt"})

      # Find the prompt field
      prompt_field = Enum.find(result.config_schema, &(&1.field == "prompt"))

      assert prompt_field != nil
      assert prompt_field.type == "textarea"
      assert is_binary(prompt_field.label)
    end

    test "returns error for unknown node type" do
      {:error, message} = Tools.get_node_type_details(%{"node_type" => "unknown"})

      assert message == "Unknown node type: unknown"
    end

    test "returns error when node_type parameter missing" do
      {:error, message} = Tools.get_node_type_details(%{})

      assert message == "node_type parameter required"
    end
  end

  describe "list_credentials/2" do
    test "returns empty list when no credentials exist" do
      org = insert(:organization)

      {:ok, result} = Tools.list_credentials(%{}, org)

      assert result.credentials == []
    end

    test "returns credentials without secrets" do
      org = insert(:organization)
      _cred = insert(:credential, organization: org, name: "My OpenAI", provider: "openai")

      {:ok, result} = Tools.list_credentials(%{}, org)

      assert length(result.credentials) == 1
      [cred] = result.credentials

      assert cred.name == "My OpenAI"
      assert cred.type == "openai"
      assert Map.has_key?(cred, :id)
      assert Map.has_key?(cred, :description)
      # Verify no secrets exposed
      refute Map.has_key?(cred, :config)
      refute Map.has_key?(cred, :api_key)
    end

    test "filters by credential type" do
      org = insert(:organization)
      _openai = insert(:credential, organization: org, name: "OpenAI", provider: "openai")
      _anthropic = insert(:credential, organization: org, name: "Anthropic", provider: "anthropic")

      {:ok, result} = Tools.list_credentials(%{"type" => "openai"}, org)

      assert length(result.credentials) == 1
      assert result.type_filter == "openai"
      assert hd(result.credentials).type == "openai"
    end

    test "returns credential type descriptions" do
      org = insert(:organization)
      _cred = insert(:credential, organization: org, name: "Stripe", provider: "stripe")

      {:ok, result} = Tools.list_credentials(%{}, org)

      [cred] = result.credentials
      assert cred.description == "Stripe for payments"
    end
  end

  describe "execute/3" do
    test "dispatches to list_node_types" do
      org = insert(:organization)

      {:ok, result} = Tools.execute("list_node_types", %{}, org)

      assert Map.has_key?(result, :categories)
    end

    test "dispatches to get_node_type_details" do
      org = insert(:organization)

      {:ok, result} = Tools.execute("get_node_type_details", %{"node_type" => "http_request"}, org)

      assert result.id == "http_request"
    end

    test "dispatches to list_credentials" do
      org = insert(:organization)

      {:ok, result} = Tools.execute("list_credentials", %{}, org)

      assert Map.has_key?(result, :credentials)
    end

    test "returns error for unknown tool" do
      org = insert(:organization)

      {:error, message} = Tools.execute("unknown_tool", %{}, org)

      assert message == "Unknown tool: unknown_tool"
    end
  end

  # ============================================
  # Manipulation Tool Tests
  # ============================================

  describe "manipulation_tool_definitions/0" do
    test "returns list of manipulation tool definitions" do
      tools = Tools.manipulation_tool_definitions()

      assert is_list(tools)
      assert length(tools) == 5

      # Verify each tool has required fields
      for tool <- tools do
        assert Map.has_key?(tool, :name)
        assert Map.has_key?(tool, :description)
        assert Map.has_key?(tool, :parameters)
      end

      # Verify specific tools exist
      tool_names = Enum.map(tools, & &1.name)
      assert "create_workflow" in tool_names
      assert "add_node" in tool_names
      assert "connect_nodes" in tool_names
      assert "update_node_config" in tool_names
      assert "get_workflow_summary" in tool_names
    end
  end

  describe "all_tool_definitions/0" do
    test "returns combined discovery and manipulation tools" do
      all_tools = Tools.all_tool_definitions()
      discovery_tools = Tools.discovery_tool_definitions()
      manipulation_tools = Tools.manipulation_tool_definitions()

      assert length(all_tools) == length(discovery_tools) + length(manipulation_tools)
      assert length(all_tools) == 8
    end
  end

  describe "create_workflow/2" do
    test "creates workflow with name and returns workflow_id" do
      org = insert(:organization)

      result = Tools.execute("create_workflow", %{"name" => "My Workflow"}, org)

      assert {:ok, %{workflow_id: wf_id, name: "My Workflow"}} = result
      assert is_binary(wf_id)
      assert result |> elem(1) |> Map.has_key?(:message)
    end

    test "creates workflow with description" do
      org = insert(:organization)

      result =
        Tools.execute(
          "create_workflow",
          %{
            "name" => "My Workflow",
            "description" => "Does something useful"
          },
          org
        )

      assert {:ok, %{workflow_id: _}} = result
    end

    test "returns error when name missing" do
      org = insert(:organization)

      result = Tools.execute("create_workflow", %{}, org)

      assert {:error, _} = result
    end
  end

  describe "add_node/1" do
    setup do
      org = insert(:organization)
      {:ok, %{workflow_id: wf_id}} = Tools.execute("create_workflow", %{"name" => "Test"}, org)
      %{org: org, workflow_id: wf_id}
    end

    test "adds node to workflow", %{org: org, workflow_id: wf_id} do
      result =
        Tools.execute(
          "add_node",
          %{
            "workflow_id" => wf_id,
            "node_type" => "trigger_webhook"
          },
          org
        )

      assert {:ok, %{node_id: node_id, type: "trigger_webhook"}} = result
      assert is_binary(node_id)
    end

    test "positions trigger nodes on left", %{org: org, workflow_id: wf_id} do
      {:ok, %{position: pos}} =
        Tools.execute(
          "add_node",
          %{
            "workflow_id" => wf_id,
            "node_type" => "trigger_webhook"
          },
          org
        )

      assert pos.x == 100
    end

    test "positions action nodes on right", %{org: org, workflow_id: wf_id} do
      {:ok, %{position: pos}} =
        Tools.execute(
          "add_node",
          %{
            "workflow_id" => wf_id,
            "node_type" => "http_request"
          },
          org
        )

      assert pos.x == 700
    end

    test "positions ai nodes in middle", %{org: org, workflow_id: wf_id} do
      {:ok, %{position: pos}} =
        Tools.execute(
          "add_node",
          %{
            "workflow_id" => wf_id,
            "node_type" => "ai_prompt"
          },
          org
        )

      assert pos.x == 400
    end

    test "uses provided position when specified", %{org: org, workflow_id: wf_id} do
      {:ok, %{position: pos}} =
        Tools.execute(
          "add_node",
          %{
            "workflow_id" => wf_id,
            "node_type" => "trigger_webhook",
            "position_x" => 250,
            "position_y" => 300
          },
          org
        )

      assert pos.x == 250
      assert pos.y == 300
    end

    test "uses custom name when provided", %{org: org, workflow_id: wf_id} do
      {:ok, %{name: name}} =
        Tools.execute(
          "add_node",
          %{
            "workflow_id" => wf_id,
            "node_type" => "trigger_webhook",
            "name" => "Custom Trigger"
          },
          org
        )

      assert name == "Custom Trigger"
    end

    test "uses default name when not provided", %{org: org, workflow_id: wf_id} do
      {:ok, %{name: name}} =
        Tools.execute(
          "add_node",
          %{
            "workflow_id" => wf_id,
            "node_type" => "trigger_webhook"
          },
          org
        )

      assert name == "Webhook Trigger"
    end

    test "returns error for missing workflow_id", %{org: org} do
      result = Tools.execute("add_node", %{"node_type" => "trigger_webhook"}, org)

      assert {:error, _} = result
    end

    test "returns error for non-existent workflow", %{org: org} do
      result =
        Tools.execute(
          "add_node",
          %{
            "workflow_id" => Ecto.UUID.generate(),
            "node_type" => "trigger_webhook"
          },
          org
        )

      assert {:error, msg} = result
      assert msg =~ "Workflow not found"
    end
  end

  describe "connect_nodes/1" do
    setup do
      org = insert(:organization)
      {:ok, %{workflow_id: wf_id}} = Tools.execute("create_workflow", %{"name" => "Test"}, org)

      {:ok, %{node_id: node1}} =
        Tools.execute("add_node", %{"workflow_id" => wf_id, "node_type" => "trigger_webhook"}, org)

      {:ok, %{node_id: node2}} =
        Tools.execute("add_node", %{"workflow_id" => wf_id, "node_type" => "http_request"}, org)

      %{org: org, workflow_id: wf_id, node1: node1, node2: node2}
    end

    test "connects two nodes", %{org: org, workflow_id: wf_id, node1: n1, node2: n2} do
      result =
        Tools.execute(
          "connect_nodes",
          %{
            "workflow_id" => wf_id,
            "source_node_id" => n1,
            "target_node_id" => n2
          },
          org
        )

      assert {:ok, %{edge_id: _, source: ^n1, target: ^n2}} = result
    end

    test "connects with optional source_handle", %{org: org, workflow_id: wf_id, node1: n1, node2: n2} do
      result =
        Tools.execute(
          "connect_nodes",
          %{
            "workflow_id" => wf_id,
            "source_node_id" => n1,
            "target_node_id" => n2,
            "source_handle" => "output"
          },
          org
        )

      assert {:ok, %{edge_id: _, message: _}} = result
    end

    test "returns error for missing required params", %{org: org, workflow_id: wf_id, node1: n1} do
      result =
        Tools.execute(
          "connect_nodes",
          %{
            "workflow_id" => wf_id,
            "source_node_id" => n1
          },
          org
        )

      assert {:error, _} = result
    end

    test "returns error for non-existent workflow", %{org: org, node1: n1, node2: n2} do
      result =
        Tools.execute(
          "connect_nodes",
          %{
            "workflow_id" => Ecto.UUID.generate(),
            "source_node_id" => n1,
            "target_node_id" => n2
          },
          org
        )

      assert {:error, msg} = result
      assert msg =~ "Workflow not found"
    end
  end

  describe "update_node_config/1" do
    setup do
      org = insert(:organization)
      {:ok, %{workflow_id: wf_id}} = Tools.execute("create_workflow", %{"name" => "Test"}, org)

      {:ok, %{node_id: node_id}} =
        Tools.execute("add_node", %{"workflow_id" => wf_id, "node_type" => "ai_prompt"}, org)

      %{org: org, workflow_id: wf_id, node_id: node_id}
    end

    test "updates node configuration", %{org: org, node_id: node_id} do
      result =
        Tools.execute(
          "update_node_config",
          %{
            "node_id" => node_id,
            "config" => %{"prompt" => "New prompt here"}
          },
          org
        )

      assert {:ok, %{node_id: ^node_id, config: config, message: _}} = result
      assert config["prompt"] == "New prompt here"
    end

    test "merges config with existing", %{org: org, node_id: node_id} do
      # First update
      Tools.execute(
        "update_node_config",
        %{
          "node_id" => node_id,
          "config" => %{"prompt" => "Prompt 1", "temperature" => 0.5}
        },
        org
      )

      # Second update should merge
      {:ok, %{config: config}} =
        Tools.execute(
          "update_node_config",
          %{
            "node_id" => node_id,
            "config" => %{"prompt" => "Prompt 2"}
          },
          org
        )

      # New value should be updated
      assert config["prompt"] == "Prompt 2"
      # Old value should be preserved
      assert config["temperature"] == 0.5
    end

    test "returns error for missing params", %{org: org} do
      result = Tools.execute("update_node_config", %{"node_id" => "abc"}, org)

      assert {:error, _} = result
    end

    test "returns error for non-existent node", %{org: org} do
      result =
        Tools.execute(
          "update_node_config",
          %{
            "node_id" => Ecto.UUID.generate(),
            "config" => %{"prompt" => "test"}
          },
          org
        )

      assert {:error, msg} = result
      assert msg =~ "Node not found"
    end
  end

  describe "get_workflow_summary/1" do
    test "returns workflow with nodes and edges" do
      org = insert(:organization)
      {:ok, %{workflow_id: wf_id}} = Tools.execute("create_workflow", %{"name" => "Summary Test"}, org)

      {:ok, %{node_id: n1}} =
        Tools.execute("add_node", %{"workflow_id" => wf_id, "node_type" => "trigger_webhook"}, org)

      {:ok, %{node_id: n2}} =
        Tools.execute("add_node", %{"workflow_id" => wf_id, "node_type" => "http_request"}, org)

      Tools.execute(
        "connect_nodes",
        %{"workflow_id" => wf_id, "source_node_id" => n1, "target_node_id" => n2},
        org
      )

      {:ok, summary} = Tools.execute("get_workflow_summary", %{"workflow_id" => wf_id}, org)

      assert summary.node_count == 2
      assert summary.edge_count == 1
      assert length(summary.nodes) == 2
      assert length(summary.edges) == 1
      assert summary.name == "Summary Test"
    end

    test "returns empty nodes and edges for new workflow" do
      org = insert(:organization)
      {:ok, %{workflow_id: wf_id}} = Tools.execute("create_workflow", %{"name" => "Empty"}, org)

      {:ok, summary} = Tools.execute("get_workflow_summary", %{"workflow_id" => wf_id}, org)

      assert summary.node_count == 0
      assert summary.edge_count == 0
      assert summary.nodes == []
      assert summary.edges == []
    end

    test "returns error for missing workflow_id", %{} do
      org = insert(:organization)
      result = Tools.execute("get_workflow_summary", %{}, org)

      assert {:error, _} = result
    end

    test "returns error for non-existent workflow" do
      org = insert(:organization)

      result =
        Tools.execute("get_workflow_summary", %{"workflow_id" => Ecto.UUID.generate()}, org)

      assert {:error, msg} = result
      assert msg =~ "Workflow not found"
    end

    test "nodes include position and config" do
      org = insert(:organization)
      {:ok, %{workflow_id: wf_id}} = Tools.execute("create_workflow", %{"name" => "Test"}, org)

      Tools.execute(
        "add_node",
        %{
          "workflow_id" => wf_id,
          "node_type" => "ai_prompt",
          "config" => %{"prompt" => "Test prompt"}
        },
        org
      )

      {:ok, summary} = Tools.execute("get_workflow_summary", %{"workflow_id" => wf_id}, org)

      [node] = summary.nodes
      assert node.type == "ai_prompt"
      assert Map.has_key?(node, :position)
      assert Map.has_key?(node, :config)
      assert node.position.x == 400
    end
  end
end
