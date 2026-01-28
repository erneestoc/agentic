defmodule Agentic.Workflows.NodeTypesTest do
  use ExUnit.Case, async: true

  alias Agentic.Workflows.NodeTypes

  # ============================================
  # Phase 12 Node Types: Stripe Integration
  # ============================================

  describe "trigger_stripe node type" do
    test "returns valid type definition" do
      type_def = NodeTypes.get("trigger_stripe")

      assert type_def != nil
      assert type_def.label == "Stripe Payment"
      assert type_def.category == :trigger
    end

    test "has correct inputs and outputs" do
      type_def = NodeTypes.get("trigger_stripe")

      assert type_def.inputs == []
      assert type_def.outputs == ["payment"]
    end

    test "has credential_id config field" do
      type_def = NodeTypes.get("trigger_stripe")

      assert %{credential_id: credential_schema} = type_def.config_schema
      assert credential_schema.type == :select
      assert credential_schema.dynamic == :stripe_credentials
      assert credential_schema.required == true
    end

    test "has correct default name" do
      type_def = NodeTypes.get("trigger_stripe")
      assert type_def.defaults.name == "Stripe Payment Trigger"
    end
  end

  describe "create_payment_link node type" do
    test "returns valid type definition" do
      type_def = NodeTypes.get("create_payment_link")

      assert type_def != nil
      assert type_def.label == "Create Payment Link"
      assert type_def.category == :action
    end

    test "has correct inputs and outputs" do
      type_def = NodeTypes.get("create_payment_link")

      assert type_def.inputs == ["trigger"]
      assert type_def.outputs == ["payment_link", "error"]
    end

    test "has required credential_id config field" do
      type_def = NodeTypes.get("create_payment_link")

      assert %{credential_id: cred_schema} = type_def.config_schema
      assert cred_schema.type == :select
      assert cred_schema.dynamic == :stripe_credentials
      assert cred_schema.required == true
    end

    test "has line_items config field with JSON type" do
      type_def = NodeTypes.get("create_payment_link")

      assert %{line_items: li_schema} = type_def.config_schema
      assert li_schema.type == :json
      assert is_binary(li_schema.default)
    end

    test "has currency config field with supported currencies" do
      type_def = NodeTypes.get("create_payment_link")

      assert %{currency: currency_schema} = type_def.config_schema
      assert currency_schema.type == :select
      assert "usd" in currency_schema.options
      assert "mxn" in currency_schema.options
      assert currency_schema.default == "usd"
    end

    test "has metadata and success_url config fields" do
      type_def = NodeTypes.get("create_payment_link")

      assert %{metadata: meta_schema, success_url: url_schema} = type_def.config_schema
      assert meta_schema.type == :keyvalue
      assert url_schema.type == :string
    end

    test "has correct default name" do
      type_def = NodeTypes.get("create_payment_link")
      assert type_def.defaults.name == "Create Payment Link"
    end
  end

  # ============================================
  # Phase 13 Node Types: AI Extract
  # ============================================

  describe "ai_extract node type" do
    test "returns valid type definition" do
      type_def = NodeTypes.get("ai_extract")

      assert type_def != nil
      assert type_def.label == "AI Extract"
      assert type_def.category == :ai
    end

    test "has credential_id config field with credential type" do
      type_def = NodeTypes.get("ai_extract")

      assert %{credential_id: cred_schema} = type_def.config_schema
      assert cred_schema.type == :credential
      assert cred_schema.required == false
    end

    test "has model config field" do
      type_def = NodeTypes.get("ai_extract")

      assert %{model: model_schema} = type_def.config_schema
      assert model_schema.type == :string
      assert model_schema.default == "gpt-4o-mini"
    end

    test "has fields config with JSON type" do
      type_def = NodeTypes.get("ai_extract")

      assert %{fields: fields_schema} = type_def.config_schema
      assert fields_schema.type == :json
      # Verify default is valid JSON
      assert {:ok, _} = Jason.decode(fields_schema.default)
    end

    test "has instructions config field" do
      type_def = NodeTypes.get("ai_extract")

      assert %{instructions: instr_schema} = type_def.config_schema
      assert instr_schema.type == :textarea
      assert is_binary(instr_schema.default)
    end

    test "has correct inputs and outputs" do
      type_def = NodeTypes.get("ai_extract")

      assert type_def.inputs == ["text"]
      assert type_def.outputs == ["data", "error"]
    end
  end

  # ============================================
  # General Lookup Behavior
  # ============================================

  describe "get/1" do
    test "returns nil for non-existent type" do
      assert NodeTypes.get("nonexistent_type") == nil
    end

    test "returns nil for empty string" do
      assert NodeTypes.get("") == nil
    end
  end

  describe "all/0" do
    test "includes trigger_stripe" do
      all_types = NodeTypes.all()
      assert Map.has_key?(all_types, "trigger_stripe")
    end

    test "includes create_payment_link" do
      all_types = NodeTypes.all()
      assert Map.has_key?(all_types, "create_payment_link")
    end

    test "includes ai_extract" do
      all_types = NodeTypes.all()
      assert Map.has_key?(all_types, "ai_extract")
    end

    test "returns a map of all node types" do
      all_types = NodeTypes.all()
      assert is_map(all_types)
      # Should have a reasonable number of types
      assert map_size(all_types) > 10
    end
  end

  describe "valid_type?/1" do
    test "returns true for trigger_stripe" do
      assert NodeTypes.valid_type?("trigger_stripe")
    end

    test "returns true for create_payment_link" do
      assert NodeTypes.valid_type?("create_payment_link")
    end

    test "returns true for ai_extract" do
      assert NodeTypes.valid_type?("ai_extract")
    end

    test "returns false for non-existent type" do
      refute NodeTypes.valid_type?("fake_type")
    end
  end

  describe "types/0" do
    test "includes Phase 12-13 node type strings" do
      types = NodeTypes.types()
      assert "trigger_stripe" in types
      assert "create_payment_link" in types
      assert "ai_extract" in types
    end
  end

  describe "default_config/1" do
    test "returns defaults for create_payment_link" do
      config = NodeTypes.default_config("create_payment_link")

      assert is_map(config)
      assert config[:currency] == "usd"
    end

    test "returns empty map for non-existent type" do
      assert NodeTypes.default_config("nonexistent") == %{}
    end
  end

  describe "default_name/1" do
    test "returns correct name for trigger_stripe" do
      assert NodeTypes.default_name("trigger_stripe") == "Stripe Payment Trigger"
    end

    test "returns correct name for create_payment_link" do
      assert NodeTypes.default_name("create_payment_link") == "Create Payment Link"
    end

    test "returns correct name for ai_extract" do
      assert NodeTypes.default_name("ai_extract") == "Extract Data with AI"
    end

    test "returns Unknown for non-existent type" do
      assert NodeTypes.default_name("nonexistent") == "Unknown"
    end
  end

  describe "by_category/0" do
    test "trigger_stripe appears in trigger category" do
      grouped = NodeTypes.by_category()
      trigger_types = grouped[:trigger] |> Enum.map(fn {type, _} -> type end)
      assert "trigger_stripe" in trigger_types
    end

    test "create_payment_link appears in action category" do
      grouped = NodeTypes.by_category()
      action_types = grouped[:action] |> Enum.map(fn {type, _} -> type end)
      assert "create_payment_link" in action_types
    end

    test "ai_extract appears in ai category" do
      grouped = NodeTypes.by_category()
      ai_types = grouped[:ai] |> Enum.map(fn {type, _} -> type end)
      assert "ai_extract" in ai_types
    end
  end

  describe "for_category/1" do
    test "returns trigger_stripe for :trigger category" do
      triggers = NodeTypes.for_category(:trigger)
      trigger_names = Enum.map(triggers, fn {type, _} -> type end)
      assert "trigger_stripe" in trigger_names
    end

    test "returns create_payment_link for :action category" do
      actions = NodeTypes.for_category(:action)
      action_names = Enum.map(actions, fn {type, _} -> type end)
      assert "create_payment_link" in action_names
    end
  end
end
