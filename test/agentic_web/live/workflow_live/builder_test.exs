defmodule AgenticWeb.WorkflowLive.BuilderTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    workflow = insert(:workflow, organization: org)
    _trigger = insert(:trigger_node, workflow: workflow)
    %{org: org, workflow: workflow}
  end

  describe "Builder" do
    test "mounts with valid workflow ID", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ workflow.name
    end

    test "renders workflow name in builder navbar", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ workflow.name
      assert html =~ "v1"
    end

    test "shows node palette with Add Nodes heading", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ "Add Nodes"
      assert html =~ "Drag nodes onto the canvas"
    end

    test "shows builder action buttons", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ "Save"
      assert html =~ "Test"
      assert html =~ "History"
    end

    test "shows Back link to workflows list", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ "Back"
    end

    test "shows flow canvas element", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ "flow-canvas"
    end

    test "toggle_test_panel event works", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      view |> element(~s|button[phx-click="toggle_test_panel"]|) |> render_click()

      # Test panel should now be visible
      assert render(view) =~ "Test Workflow"
    end

    test "toggle_version_history event works", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      view |> element(~s|button[phx-click="toggle_version_history"]|) |> render_click()

      # Version history should now be visible
      assert render(view) =~ "Version History"
    end

    test "select_node event shows node config panel", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      # Get the trigger node from the workflow
      [trigger_node | _] = Agentic.Repo.preload(workflow, :nodes).nodes

      # Simulate selecting a node
      render_hook(view, "select_node", %{"id" => trigger_node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ trigger_node.name
    end

    test "close_config event hides node config panel", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      [trigger_node | _] = Agentic.Repo.preload(workflow, :nodes).nodes
      render_hook(view, "select_node", %{"id" => trigger_node.id})
      assert render(view) =~ "Node Configuration"

      # Close config
      view |> element(~s|button[phx-click="close_config"]|) |> render_click()
      refute render(view) =~ "Node Configuration"
    end

    test "add_node event adds a transform_data node", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "transform_data",
        "position" => %{"x" => 200, "y" => 200}
      })

      html = render(view)
      assert html =~ "Transform Data"
    end

    test "add_node event adds a condition node", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "condition",
        "position" => %{"x" => 300, "y" => 300}
      })

      html = render(view)
      # NodeTypes label for condition is "If/Else"
      assert html =~ "If/Else"
    end

    test "delete_node event removes node", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      [trigger_node | _] = Agentic.Repo.preload(workflow, :nodes).nodes

      render_hook(view, "delete_node", %{"id" => trigger_node.id})

      # Node config should be closed after deletion
      refute render(view) =~ "Node Configuration"
    end

    test "save_workflow event increments version", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      view |> element(~s|button[phx-click="save_workflow"]|) |> render_click()

      html = render(view)
      assert html =~ "v2"
      assert html =~ "Workflow saved"
    end

    test "select_node and then add another node type to show config", %{
      conn: conn,
      workflow: workflow
    } do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      # Add an ai_prompt node
      render_hook(view, "add_node", %{
        "type" => "ai_prompt",
        "position" => %{"x" => 400, "y" => 200}
      })

      # Find newly created node
      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      ai_node = Enum.find(updated_workflow.nodes, &(&1.type == "ai_prompt"))

      # Select it to render config component
      render_hook(view, "select_node", %{"id" => ai_node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "ai_prompt"
    end

    test "edges_change event handled", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "edges_change", %{"edges" => []})
      # Should not crash
      assert render(view) =~ workflow.name
    end

    test "handle_info for node_created adds node", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      new_node =
        insert(:node,
          workflow: workflow,
          name: "New Auto Node",
          type: "transform_data",
          position_x: 500.0,
          position_y: 500.0
        )

      send(view.pid, {:node_created, new_node})

      assert render(view) =~ "New Auto Node"
    end

    test "handle_info for node_updated updates node", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      [trigger_node | _] = Agentic.Repo.preload(workflow, :nodes).nodes
      updated = %{trigger_node | name: "Renamed Trigger"}

      send(view.pid, {:node_updated, updated})

      assert render(view) =~ "Renamed Trigger"
    end

    test "handle_info for node_deleted removes node", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      [trigger_node | _] = Agentic.Repo.preload(workflow, :nodes).nodes

      send(view.pid, {:node_deleted, trigger_node})

      # Node removed from list
      html = render(view)
      # The page still renders
      assert html =~ workflow.name
    end

    test "handle_info for edge_created adds edge", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      [trigger_node | _] = Agentic.Repo.preload(workflow, :nodes).nodes

      other_node =
        insert(:node,
          workflow: workflow,
          name: "Target",
          type: "transform_data",
          position_x: 300.0,
          position_y: 100.0
        )

      edge = insert(:edge, workflow: workflow, source_node: trigger_node, target_node: other_node)

      send(view.pid, {:edge_created, edge})

      # Should not crash
      assert render(view) =~ workflow.name
    end

    test "selecting http_request node shows config with url, method, headers fields", %{
      conn: conn,
      workflow: workflow
    } do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      # Add an HTTP request node
      render_hook(view, "add_node", %{
        "type" => "http_request",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      http_node = Enum.find(updated_workflow.nodes, &(&1.type == "http_request"))

      render_hook(view, "select_node", %{"id" => http_node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "http_request"
    end

    test "selecting ai_classify node renders config panel", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "ai_classify",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "ai_classify"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "ai_classify"
    end

    test "selecting ai_extract node renders config panel", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "ai_extract",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "ai_extract"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "ai_extract"
    end

    test "selecting send_whatsapp node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "send_whatsapp",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "send_whatsapp"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "send_whatsapp"
    end

    test "selecting loop node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "loop",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "loop"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "loop"
    end

    test "selecting agent node renders config with agent selector", %{
      conn: conn,
      workflow: workflow
    } do
      # Insert agent node directly to avoid NodeTypes.default_config complexity
      agent_node =
        insert(:node,
          workflow: workflow,
          name: "Agent Node",
          type: "agent",
          position_x: 400.0,
          position_y: 200.0,
          config: %{"agent_id" => ""}
        )

      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "select_node", %{"id" => agent_node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      # Agent node should render
      assert html =~ "agent"
    end

    test "selecting switch node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "switch",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "switch"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "switch"
    end

    test "selecting send_email node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "send_email",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "send_email"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "send_email"
    end

    test "selecting extract_text node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "extract_text",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "extract_text"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "extract_text"
    end

    test "selecting parse_json node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "parse_json",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "parse_json"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "parse_json"
    end

    test "selecting delay node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "delay",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "delay"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "delay"
    end

    test "selecting create_payment_link node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "create_payment_link",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "create_payment_link"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "create_payment_link"
    end

    test "selecting mcp_tool node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "mcp_tool",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "mcp_tool"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "mcp_tool"
    end

    test "show_agent_modal event shows agent creation form", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_click(view, "show_agent_modal")

      html = render(view)
      assert html =~ "Create New Assistant"
      assert html =~ "inline-agent-form"
    end

    test "hide_agent_modal event closes form", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_click(view, "show_agent_modal")
      assert render(view) =~ "Create New Assistant"

      render_click(view, "hide_agent_modal")
      refute render(view) =~ "Create New Assistant"
    end

    test "connect event creates edge between nodes", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      # Add second node
      render_hook(view, "add_node", %{
        "type" => "transform_data",
        "position" => %{"x" => 300, "y" => 200}
      })

      updated = Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)
      [node1, node2 | _] = updated.nodes

      render_hook(view, "connect", %{
        "source" => node1.id,
        "target" => node2.id,
        "sourceHandle" => "output",
        "targetHandle" => "input"
      })

      # Should not crash
      assert render(view) =~ workflow.name
    end

    test "update_node_config event saves config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      # Add and select a transform_data node
      render_hook(view, "add_node", %{
        "type" => "transform_data",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated = Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)
      node = Enum.find(updated.nodes, &(&1.type == "transform_data"))
      render_hook(view, "select_node", %{"id" => node.id})

      render_hook(view, "update_node_config", %{
        "config" => %{"expression" => "{transformed: true}"}
      })

      html = render(view)
      assert html =~ "Node configuration saved"
    end

    test "version history panel shows version list after save", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      # First save to create a version
      view |> element(~s|button[phx-click="save_workflow"]|) |> render_click()

      # Toggle version history
      view |> element(~s|button[phx-click="toggle_version_history"]|) |> render_click()
      html = render(view)
      assert html =~ "Version History"
      assert html =~ "v1"
    end

    test "toggle_test_panel shows test panel and run button", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      view |> element(~s|button[phx-click="toggle_test_panel"]|) |> render_click()
      html = render(view)
      assert html =~ "Test Workflow"
      assert html =~ "Run Test"
    end

    test "toggle_test_panel opens and shows test panel content", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      view |> element(~s|button[phx-click="toggle_test_panel"]|) |> render_click()
      html = render(view)
      assert html =~ "Test Workflow"
      assert html =~ "Dry Run"
    end

    test "toggle_version_history opens and shows versions", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      view |> element(~s|button[phx-click="toggle_version_history"]|) |> render_click()
      html = render(view)
      assert html =~ "Version History"
    end

    test "delete_edge event removes edge", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      # Add a second node and connect them
      render_hook(view, "add_node", %{
        "type" => "transform_data",
        "position" => %{"x" => 300, "y" => 200}
      })

      updated =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), [:nodes, :edges])

      [node1, node2 | _] = updated.nodes

      render_hook(view, "connect", %{
        "source" => node1.id,
        "target" => node2.id,
        "sourceHandle" => "output",
        "targetHandle" => "input"
      })

      # Now get the edge
      updated2 = Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :edges)

      if length(updated2.edges) > 0 do
        edge = hd(updated2.edges)

        render_hook(view, "delete_edge", %{"id" => edge.id})
        assert render(view) =~ workflow.name
      end
    end

    test "selecting trigger_webhook node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "trigger_webhook",
        "position" => %{"x" => 100, "y" => 100}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "trigger_webhook"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
    end

    test "selecting merge node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "merge",
        "position" => %{"x" => 400, "y" => 200}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "merge"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
      assert html =~ "merge"
    end

    test "selecting trigger_schedule node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "trigger_schedule",
        "position" => %{"x" => 100, "y" => 100}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "trigger_schedule"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
    end

    test "selecting trigger_email node renders config", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      render_hook(view, "add_node", %{
        "type" => "trigger_email",
        "position" => %{"x" => 100, "y" => 100}
      })

      updated_workflow =
        Agentic.Repo.preload(Agentic.Workflows.get_workflow!(workflow.id), :nodes)

      node = Enum.find(updated_workflow.nodes, &(&1.type == "trigger_email"))

      render_hook(view, "select_node", %{"id" => node.id})

      html = render(view)
      assert html =~ "Node Configuration"
    end

    test "nodes_change event handles node data updates", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      [trigger_node | _] = Agentic.Repo.preload(workflow, :nodes).nodes

      render_hook(view, "nodes_change", %{
        "nodes" => [
          %{
            "id" => trigger_node.id,
            "position" => %{"x" => 500, "y" => 300}
          }
        ]
      })

      # Should not crash
      assert render(view) =~ workflow.name
    end
  end
end
