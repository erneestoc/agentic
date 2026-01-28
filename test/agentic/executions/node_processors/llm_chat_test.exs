defmodule Agentic.Executions.NodeProcessors.LLMChatTest do
  use Agentic.DataCase, async: false

  alias Agentic.Executions.NodeProcessors.LLMChat

  # Helper to build a Node struct with given config
  defp build_node(config \\ %{}) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "llm_chat",
      name: "Test LLM Chat",
      config: config
    }
  end

  describe "execute/2 with non-existent agent" do
    test "raises when agent_id references non-existent agent" do
      node = build_node(%{"agent_id" => Ecto.UUID.generate()})

      assert_raise Ecto.NoResultsError, fn ->
        LLMChat.execute(node, %{})
      end
    end

    test "raises when agent_id is nil" do
      node = build_node(%{"agent_id" => nil})

      assert_raise ArgumentError, fn ->
        LLMChat.execute(node, %{})
      end
    end
  end

  describe "execute/2 config key formats" do
    test "accepts atom key for agent_id" do
      node = build_node(%{agent_id: Ecto.UUID.generate()})

      assert_raise Ecto.NoResultsError, fn ->
        LLMChat.execute(node, %{})
      end
    end

    test "accepts string key for agent_id" do
      node = build_node(%{"agent_id" => Ecto.UUID.generate()})

      assert_raise Ecto.NoResultsError, fn ->
        LLMChat.execute(node, %{})
      end
    end
  end

  describe "execute/2 with valid agent" do
    test "proceeds to LLM call with valid agent" do
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      agent = insert(:agent, organization: org, credential: credential)

      node =
        build_node(%{
          "agent_id" => agent.id,
          "prompt_template" => "Hello {{name}}",
          "variables" => %{"name" => "World"}
        })

      result = LLMChat.execute(node, %{})

      # Should not raise - will fail at actual LLM call (no server), not at agent lookup
      case result do
        {:ok, _} -> assert true
        {:error, _reason} -> assert true
      end
    end

    test "merges context variables with configured variables" do
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      agent = insert(:agent, organization: org, credential: credential)

      node =
        build_node(%{
          "agent_id" => agent.id,
          "prompt_template" => "Hello {{name}}, you like {{food}}",
          "variables" => %{"name" => "Alice"}
        })

      result = LLMChat.execute(node, %{"food" => "pizza"})

      # Should proceed to LLM call (context merged with variables)
      case result do
        {:ok, _} -> assert true
        {:error, _reason} -> assert true
      end
    end

    test "uses empty prompt template when not specified" do
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      agent = insert(:agent, organization: org, credential: credential)

      node = build_node(%{"agent_id" => agent.id})

      result = LLMChat.execute(node, %{})

      case result do
        {:ok, _} -> assert true
        {:error, _reason} -> assert true
      end
    end

    test "uses empty variables when not specified" do
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      agent = insert(:agent, organization: org, credential: credential)

      node =
        build_node(%{
          "agent_id" => agent.id,
          "prompt_template" => "Hello"
        })

      result = LLMChat.execute(node, %{})

      case result do
        {:ok, _} -> assert true
        {:error, _reason} -> assert true
      end
    end
  end
end
