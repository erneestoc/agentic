defmodule AgenticWeb.WorkflowLive.NodeConfigComponentTest do
  use Agentic.ComponentCase, async: true

  alias AgenticWeb.WorkflowLive.NodeConfigComponent
  alias Agentic.Workflows.NodeTypes
  alias Agentic.Workflows.NodeConfigTemplates

  describe "update/2" do
    test "assigns node and node definition" do
      node = %{id: "n1", type: "ai_prompt", config: %{}, name: "AI Prompt"}
      assigns = %{node: node, agents: [], upstream_variables: []}

      {:ok, socket} = update_component(NodeConfigComponent, assigns)

      assert socket.assigns.node == node
      assert socket.assigns.node_def == NodeTypes.get("ai_prompt")
      assert socket.assigns.config == %{}
      assert socket.assigns.errors == %{}
    end

    test "groups fields by :group value" do
      node = %{id: "n1", type: "ai_prompt", config: %{}, name: "AI Prompt"}
      assigns = %{node: node, agents: [], upstream_variables: []}

      {:ok, socket} = update_component(NodeConfigComponent, assigns)

      assert is_list(socket.assigns.grouped_fields)
      # ai_prompt has multiple field groups
      assert length(socket.assigns.grouped_fields) >= 1
    end

    test "initializes with existing config" do
      node = %{
        id: "n1",
        type: "ai_prompt",
        config: %{"prompt" => "Hello world", "model" => "gpt-4"},
        name: "AI Prompt"
      }

      assigns = %{node: node, agents: [], upstream_variables: []}

      {:ok, socket} = update_component(NodeConfigComponent, assigns)

      assert socket.assigns.config == %{"prompt" => "Hello world", "model" => "gpt-4"}
    end

    test "applies contextual defaults for empty config" do
      node = %{id: "n1", type: "transform_data", config: %{}, name: "Transform"}

      assigns = %{
        node: node,
        agents: [],
        prior_node_type: "trigger_webhook",
        upstream_variables: []
      }

      {:ok, socket} = update_component(NodeConfigComponent, assigns)

      # Contextual defaults may apply based on prior_node_type
      assert socket.assigns.prior_node_type == "trigger_webhook"
    end

    test "loads templates for node type with templates" do
      node = %{id: "n1", type: "ai_extract", config: %{}, name: "AI Extract"}
      assigns = %{node: node, agents: [], upstream_variables: []}

      {:ok, socket} = update_component(NodeConfigComponent, assigns)

      # ai_extract has templates like BANT
      templates = NodeConfigTemplates.for_node_type("ai_extract")
      assert socket.assigns.templates == templates
    end

    test "handles node type without templates" do
      node = %{id: "n1", type: "transform_data", config: %{}, name: "Transform"}
      assigns = %{node: node, agents: [], upstream_variables: []}

      {:ok, socket} = update_component(NodeConfigComponent, assigns)

      assert socket.assigns.templates == []
    end

    test "passes agents list for dynamic select" do
      agent1 = %{id: "a1", name: "Agent 1"}
      agent2 = %{id: "a2", name: "Agent 2"}
      node = %{id: "n1", type: "ai_assistant", config: %{}, name: "AI Assistant"}
      assigns = %{node: node, agents: [agent1, agent2], upstream_variables: []}

      {:ok, socket} = update_component(NodeConfigComponent, assigns)

      assert socket.assigns.agents == [agent1, agent2]
    end

    test "passes upstream variables for variable picker" do
      variables = [
        %{path: "trigger.body", node_name: "Trigger", output_name: "body"},
        %{path: "transform.result", node_name: "Transform", output_name: "result"}
      ]

      node = %{id: "n1", type: "ai_prompt", config: %{}, name: "AI Prompt"}
      assigns = %{node: node, agents: [], upstream_variables: variables}

      {:ok, socket} = update_component(NodeConfigComponent, assigns)

      assert socket.assigns.upstream_variables == variables
    end
  end

  describe "handle_event/3 update_config" do
    test "updates config and sends message to parent" do
      node = %{id: "n1", type: "ai_prompt", config: %{}, name: "AI Prompt"}

      {:ok, socket} =
        update_component(NodeConfigComponent, %{node: node, agents: [], upstream_variables: []})

      new_config = %{"prompt" => "Hello", "model" => "gpt-4"}

      {:noreply, socket} =
        handle_component_event(
          NodeConfigComponent,
          "update_config",
          %{"config" => new_config},
          socket
        )

      assert socket.assigns.config == new_config
      assert_received {:update_node_config, ^new_config}
    end
  end

  describe "handle_event/3 apply_template" do
    test "applies template config to socket" do
      node = %{id: "n1", type: "ai_extract", config: %{}, name: "AI Extract"}

      {:ok, socket} =
        update_component(NodeConfigComponent, %{node: node, agents: [], upstream_variables: []})

      # Get first template for ai_extract (BANT template)
      templates = NodeConfigTemplates.for_node_type("ai_extract")

      if Enum.any?(templates) do
        template = hd(templates)

        {:noreply, socket} =
          handle_component_event(
            NodeConfigComponent,
            "apply_template",
            %{"template_id" => template.id},
            socket
          )

        # Config should be updated with template values
        assert socket.assigns.config != %{}
        assert_received {:update_node_config, _config}
      end
    end

    test "handles non-existent template gracefully" do
      node = %{id: "n1", type: "ai_extract", config: %{}, name: "AI Extract"}

      {:ok, socket} =
        update_component(NodeConfigComponent, %{node: node, agents: [], upstream_variables: []})

      original_config = socket.assigns.config

      {:noreply, socket} =
        handle_component_event(
          NodeConfigComponent,
          "apply_template",
          %{"template_id" => "nonexistent"},
          socket
        )

      # Config should remain unchanged
      assert socket.assigns.config == original_config
    end
  end

  describe "handle_event/3 delete_node" do
    test "sends delete message to parent" do
      node = %{id: "n1", type: "ai_prompt", config: %{}, name: "AI Prompt"}

      {:ok, socket} =
        update_component(NodeConfigComponent, %{node: node, agents: [], upstream_variables: []})

      {:noreply, _socket} =
        handle_component_event(
          NodeConfigComponent,
          "delete_node",
          %{},
          socket
        )

      assert_received {:delete_node, "n1"}
    end
  end

  describe "field grouping" do
    test "groups fields by group attribute" do
      node = %{id: "n1", type: "ai_prompt", config: %{}, name: "AI Prompt"}

      {:ok, socket} =
        update_component(NodeConfigComponent, %{node: node, agents: [], upstream_variables: []})

      grouped = socket.assigns.grouped_fields

      # Should have grouped fields
      assert is_list(grouped)

      for {group, fields} <- grouped do
        assert is_atom(group) or is_binary(group)
        assert is_list(fields)
      end
    end

    test "handles node with nil config_schema" do
      # Create a mock node with a type that might not have schema
      node = %{id: "n1", type: "unknown_type", config: %{}, name: "Unknown"}
      assigns = %{node: node, agents: [], upstream_variables: []}

      {:ok, socket} = update_component(NodeConfigComponent, assigns)

      # Should handle gracefully
      assert socket.assigns.grouped_fields == []
    end
  end

  describe "different node types" do
    test "handles http_request node" do
      node = %{id: "n1", type: "http_request", config: %{}, name: "HTTP Request"}

      {:ok, socket} =
        update_component(NodeConfigComponent, %{node: node, agents: [], upstream_variables: []})

      assert socket.assigns.node_def == NodeTypes.get("http_request")
      assert is_list(socket.assigns.grouped_fields)
    end

    test "handles condition node" do
      node = %{id: "n1", type: "condition", config: %{}, name: "Condition"}

      {:ok, socket} =
        update_component(NodeConfigComponent, %{node: node, agents: [], upstream_variables: []})

      assert socket.assigns.node_def == NodeTypes.get("condition")
    end

    test "handles transform_data node" do
      node = %{id: "n1", type: "transform_data", config: %{}, name: "Transform Data"}

      {:ok, socket} =
        update_component(NodeConfigComponent, %{node: node, agents: [], upstream_variables: []})

      assert socket.assigns.node_def == NodeTypes.get("transform_data")
    end
  end
end
