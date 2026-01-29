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
end
