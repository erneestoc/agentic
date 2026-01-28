defmodule Agentic.Workflows.NodeConfigTemplatesTest do
  use ExUnit.Case, async: true

  alias Agentic.Workflows.NodeConfigTemplates

  describe "for_node_type/1" do
    test "returns templates for ai_prompt" do
      templates = NodeConfigTemplates.for_node_type("ai_prompt")
      assert is_list(templates)
      assert length(templates) > 0
      assert Enum.all?(templates, fn t -> Map.has_key?(t, :id) end)
      assert Enum.all?(templates, fn t -> Map.has_key?(t, :name) end)
      assert Enum.all?(templates, fn t -> Map.has_key?(t, :config) end)
    end

    test "returns templates for ai_classify" do
      templates = NodeConfigTemplates.for_node_type("ai_classify")
      assert length(templates) > 0

      ids = Enum.map(templates, & &1.id)
      assert "sentiment" in ids
      assert "intent" in ids
      assert "priority" in ids
    end

    test "returns templates for ai_extract" do
      templates = NodeConfigTemplates.for_node_type("ai_extract")
      assert length(templates) > 0

      ids = Enum.map(templates, & &1.id)
      assert "contact_info" in ids
      assert "order_details" in ids
      assert "address" in ids
    end

    test "returns templates for http_request" do
      templates = NodeConfigTemplates.for_node_type("http_request")
      assert length(templates) > 0

      ids = Enum.map(templates, & &1.id)
      assert "json_get" in ids
      assert "json_post" in ids
    end

    test "returns templates for send_whatsapp" do
      templates = NodeConfigTemplates.for_node_type("send_whatsapp")
      assert length(templates) > 0
    end

    test "returns templates for send_email" do
      templates = NodeConfigTemplates.for_node_type("send_email")
      assert length(templates) > 0
    end

    test "returns templates for agent" do
      templates = NodeConfigTemplates.for_node_type("agent")
      assert length(templates) > 0

      ids = Enum.map(templates, & &1.id)
      assert "helpful_assistant" in ids
    end

    test "returns templates for mcp_tool" do
      templates = NodeConfigTemplates.for_node_type("mcp_tool")
      assert length(templates) > 0
    end

    test "returns empty list for unknown type" do
      assert [] = NodeConfigTemplates.for_node_type("unknown_type")
    end

    test "returns empty list for nil" do
      assert [] = NodeConfigTemplates.for_node_type(nil)
    end
  end

  describe "all/0" do
    test "returns a map of all templates" do
      all = NodeConfigTemplates.all()
      assert is_map(all)
      assert Map.has_key?(all, "ai_prompt")
      assert Map.has_key?(all, "ai_classify")
      assert Map.has_key?(all, "http_request")
    end
  end

  describe "get/2" do
    test "returns specific template by type and id" do
      template = NodeConfigTemplates.get("ai_prompt", "gpt4_analysis")
      assert template != nil
      assert template.id == "gpt4_analysis"
      assert template.name == "GPT-4 Analysis"
      assert is_map(template.config)
    end

    test "returns nil for nonexistent template id" do
      assert nil == NodeConfigTemplates.get("ai_prompt", "nonexistent")
    end

    test "returns nil for nonexistent type" do
      assert nil == NodeConfigTemplates.get("nonexistent", "gpt4_analysis")
    end

    test "returns sentiment template for ai_classify" do
      template = NodeConfigTemplates.get("ai_classify", "sentiment")
      assert template.name == "Sentiment Analysis"
      assert is_list(template.config.categories)
    end

    test "returns bant_qualification template for ai_extract" do
      template = NodeConfigTemplates.get("ai_extract", "bant_qualification")
      assert template != nil
      assert template.id == "bant_qualification"
    end
  end

  describe "node_types_with_templates/0" do
    test "returns list of node types that have templates" do
      types = NodeConfigTemplates.node_types_with_templates()
      assert is_list(types)
      assert "ai_prompt" in types
      assert "ai_classify" in types
      assert "ai_extract" in types
      assert "http_request" in types
      assert "send_whatsapp" in types
      assert "agent" in types
    end
  end
end
