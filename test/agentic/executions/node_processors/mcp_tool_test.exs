defmodule Agentic.Executions.NodeProcessors.MCPToolTest do
  use Agentic.DataCase, async: false

  alias Agentic.Executions.NodeProcessors.MCPTool

  # Helper to build a Node struct with given config
  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "mcp_tool",
      name: "Test MCP Tool",
      config: config
    }
  end

  describe "execute/2 missing server_id" do
    test "returns error when server_id is nil" do
      node = build_node(%{"server_id" => nil, "tool_name" => "test_tool"})

      assert {:error, "server_id is required"} = MCPTool.execute(node, %{})
    end

    test "returns error when server_id is empty string" do
      node = build_node(%{"server_id" => "", "tool_name" => "test_tool"})

      assert {:error, "server_id is required"} = MCPTool.execute(node, %{})
    end

    test "returns error when server_id is not provided" do
      node = build_node(%{"tool_name" => "test_tool"})

      assert {:error, "server_id is required"} = MCPTool.execute(node, %{})
    end
  end

  describe "execute/2 missing tool_name" do
    test "returns error when tool_name is nil" do
      node = build_node(%{"server_id" => "some-server", "tool_name" => nil})

      assert {:error, "tool_name is required"} = MCPTool.execute(node, %{})
    end

    test "returns error when tool_name is empty string" do
      node = build_node(%{"server_id" => "some-server", "tool_name" => ""})

      assert {:error, "tool_name is required"} = MCPTool.execute(node, %{})
    end

    test "returns error when tool_name is not provided" do
      node = build_node(%{"server_id" => "some-server"})

      assert {:error, "tool_name is required"} = MCPTool.execute(node, %{})
    end
  end

  describe "execute/2 non-existent server" do
    test "returns error when server_id references non-existent server" do
      fake_id = Ecto.UUID.generate()

      node =
        build_node(%{
          "server_id" => fake_id,
          "tool_name" => "test_tool"
        })

      assert {:error, "MCP server not found: " <> ^fake_id} = MCPTool.execute(node, %{})
    end
  end

  describe "execute/2 on_error continue mode" do
    test "returns ok with skipped flag when on_error is continue and server missing" do
      fake_id = Ecto.UUID.generate()

      node =
        build_node(%{
          "server_id" => fake_id,
          "tool_name" => "test_tool",
          "on_error" => "continue"
        })

      assert {:ok, %{error: _, tool: "test_tool", skipped: true}} =
               MCPTool.execute(node, %{})
    end

    test "returns error when on_error is fail (default) and server missing" do
      fake_id = Ecto.UUID.generate()

      node =
        build_node(%{
          "server_id" => fake_id,
          "tool_name" => "test_tool"
        })

      assert {:error, _reason} = MCPTool.execute(node, %{})
    end
  end

  describe "execute/2 missing both server_id and tool_name" do
    test "returns error for server_id first (validates in order)" do
      node = build_node(%{})

      assert {:error, "server_id is required"} = MCPTool.execute(node, %{})
    end
  end

  describe "execute/2 arguments parsing" do
    test "returns error for non-existent server even with valid arguments" do
      fake_id = Ecto.UUID.generate()

      node =
        build_node(%{
          "server_id" => fake_id,
          "tool_name" => "test_tool",
          "arguments" => Jason.encode!(%{"key" => "value"})
        })

      assert {:error, "MCP server not found: " <> ^fake_id} = MCPTool.execute(node, %{})
    end
  end

  describe "execute/2 config key formats" do
    test "accepts atom keys" do
      node = build_node(%{server_id: nil, tool_name: "test"})

      assert {:error, "server_id is required"} = MCPTool.execute(node, %{})
    end

    test "accepts string keys" do
      node = build_node(%{"server_id" => nil, "tool_name" => "test"})

      assert {:error, "server_id is required"} = MCPTool.execute(node, %{})
    end
  end
end
