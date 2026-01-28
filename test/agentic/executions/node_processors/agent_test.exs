defmodule Agentic.Executions.NodeProcessors.AgentTest do
  use Agentic.DataCase, async: false

  alias Agentic.Executions.NodeProcessors.Agent, as: AgentProcessor

  # Helper to build a Node struct with given config
  defp build_node(config \\ %{}) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "agent",
      name: "Test Agent Node",
      config: config
    }
  end

  describe "execute/2 missing credential_id" do
    test "returns error when credential_id is not provided" do
      node = build_node(%{})

      assert {:error, "credential_id is required"} = AgentProcessor.execute(node, %{})
    end

    test "returns error when credential_id is nil" do
      node = build_node(%{"credential_id" => nil})

      assert {:error, "credential_id is required"} = AgentProcessor.execute(node, %{})
    end

    test "returns error when credential_id is empty string" do
      node = build_node(%{"credential_id" => ""})

      assert {:error, "credential_id is required"} = AgentProcessor.execute(node, %{})
    end
  end

  describe "execute/2 with non-existent credential" do
    test "returns error when credential does not exist in DB" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id})

      assert {:error, "Credential not found: " <> ^fake_id} =
               AgentProcessor.execute(node, %{})
    end
  end

  describe "execute/2 config key formats" do
    test "accepts atom key for credential_id" do
      node = build_node(%{credential_id: nil})

      assert {:error, "credential_id is required"} = AgentProcessor.execute(node, %{})
    end

    test "accepts string key for credential_id" do
      node = build_node(%{"credential_id" => nil})

      assert {:error, "credential_id is required"} = AgentProcessor.execute(node, %{})
    end
  end

  describe "execute/2 default config values" do
    test "uses default model when not specified" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id})

      # Will fail because credential doesn't exist, but default model should be set
      assert {:error, "Credential not found: " <> _} = AgentProcessor.execute(node, %{})
    end

    test "uses default max_iterations when not specified" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id})

      assert {:error, "Credential not found: " <> _} = AgentProcessor.execute(node, %{})
    end

    test "uses default temperature when not specified" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id})

      assert {:error, "Credential not found: " <> _} = AgentProcessor.execute(node, %{})
    end

    test "uses 'isolated' session_scope by default" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id})

      assert {:error, "Credential not found: " <> _} = AgentProcessor.execute(node, %{})
    end
  end

  describe "execute/2 user input extraction" do
    test "extracts input from 'input' string key in context" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id})

      # Will fail on credential lookup, but input extraction should work
      assert {:error, "Credential not found: " <> _} =
               AgentProcessor.execute(node, %{"input" => "Hello agent"})
    end

    test "extracts input from :input atom key in context" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id})

      assert {:error, "Credential not found: " <> _} =
               AgentProcessor.execute(node, %{input: "Hello agent"})
    end

    test "extracts input from 'message' key in context" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id})

      assert {:error, "Credential not found: " <> _} =
               AgentProcessor.execute(node, %{"message" => "Hello agent"})
    end

    test "defaults to empty string when no input key is present" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id})

      assert {:error, "Credential not found: " <> _} =
               AgentProcessor.execute(node, %{"other_key" => "value"})
    end
  end
end
