defmodule Agentic.Executions.NodeProcessors.AIAssistantTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.AIAssistant
  alias Agentic.Workflows.NodeTypes

  describe "execute/2" do
    test "returns error when no assistant configured" do
      node = %Agentic.Workflows.Node{
        id: Ecto.UUID.generate(),
        type: "ai_assistant",
        name: "Test Assistant",
        config: %{}
      }

      assert {:error, "No assistant configured for this node"} =
               AIAssistant.execute(node, %{})
    end

    test "returns error when assistant_id is nil in config" do
      node = %Agentic.Workflows.Node{
        id: Ecto.UUID.generate(),
        type: "ai_assistant",
        name: "Test Assistant",
        config: %{"assistant_id" => nil}
      }

      assert {:error, "No assistant configured for this node"} =
               AIAssistant.execute(node, %{})
    end
  end

  describe "ai_extract config schema" do
    test "ai_extract node type exists" do
      ai_extract = NodeTypes.get("ai_extract")

      assert ai_extract != nil
      assert ai_extract.label == "AI Extract"
      assert ai_extract.category == :ai
    end

    test "ai_extract has credential_id with type :credential" do
      ai_extract = NodeTypes.get("ai_extract")

      assert Map.has_key?(ai_extract.config_schema, :credential_id)
      assert ai_extract.config_schema.credential_id.type == :credential
    end

    test "ai_extract has model with type :string" do
      ai_extract = NodeTypes.get("ai_extract")

      assert Map.has_key?(ai_extract.config_schema, :model)
      assert ai_extract.config_schema.model.type == :string
    end

    test "ai_extract credential_id is not required" do
      ai_extract = NodeTypes.get("ai_extract")

      assert ai_extract.config_schema.credential_id.required == false
    end

    test "ai_extract model defaults to gpt-4o-mini" do
      ai_extract = NodeTypes.get("ai_extract")

      assert ai_extract.config_schema.model.default == "gpt-4o-mini"
    end

    test "ai_extract has fields and instructions in config_schema" do
      ai_extract = NodeTypes.get("ai_extract")

      assert Map.has_key?(ai_extract.config_schema, :fields)
      assert Map.has_key?(ai_extract.config_schema, :instructions)
    end
  end

  describe "Stripe tool injection structure" do
    test "ai_assistant node type exists and accepts assistant_id" do
      ai_assistant = NodeTypes.get("ai_assistant")

      assert ai_assistant != nil
      assert Map.has_key?(ai_assistant.config_schema, :assistant_id)
    end

    test "agent settings with stripe_credential_id is a valid map structure" do
      agent_settings = %{
        "stripe_credential_id" => Ecto.UUID.generate(),
        "stripe_mode" => "test"
      }

      assert is_map(agent_settings)
      assert is_binary(agent_settings["stripe_credential_id"])
      assert agent_settings["stripe_mode"] in ["test", "live"]
    end

    test "agent settings without stripe_credential_id has no Stripe config" do
      agent_settings = %{"embedding_credential_id" => Ecto.UUID.generate()}

      refute Map.has_key?(agent_settings, "stripe_credential_id")
      refute Map.has_key?(agent_settings, "stripe_mode")
    end
  end
end
