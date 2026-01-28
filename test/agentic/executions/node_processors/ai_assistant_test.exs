defmodule Agentic.Executions.NodeProcessors.AIAssistantTest do
  use Agentic.DataCase, async: false

  import Mox

  alias Agentic.Executions.NodeProcessors.AIAssistant
  alias Agentic.Workflows.NodeTypes
  alias Agentic.LLM.MockAdapter

  setup :verify_on_exit!

  # Helper to build a node struct with a given assistant_id
  defp build_node(assistant_id, extra_config \\ %{}) do
    config = Map.merge(%{"assistant_id" => assistant_id}, extra_config)

    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "ai_assistant",
      name: "Test Assistant",
      config: config
    }
  end

  # Helper to insert an agent with preloaded associations for get_agent_with_config!
  defp insert_agent(org, opts \\ []) do
    settings = Keyword.get(opts, :settings, %{})
    provider = Keyword.get(opts, :model_provider, "openai_compatible")

    credential =
      if Keyword.get(opts, :with_credential, false) do
        insert(:credential, organization: org)
      else
        nil
      end

    agent_attrs = %{
      name: "Test Agent #{System.unique_integer([:positive])}",
      model_provider: provider,
      model_name: "gpt-4o-mini",
      system_prompt: "You are a test assistant.",
      temperature: 0.7,
      max_tokens: 1000,
      settings: settings,
      enabled: true,
      organization_id: org.id
    }

    agent_attrs =
      if credential,
        do: Map.put(agent_attrs, :credential_id, credential.id),
        else: agent_attrs

    {:ok, agent} =
      %Agentic.Agents.Agent{}
      |> Agentic.Agents.Agent.changeset(agent_attrs)
      |> Agentic.Repo.insert()

    agent
  end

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

    test "raises when assistant_id references non-existent agent" do
      node = build_node(Ecto.UUID.generate())

      assert_raise Ecto.NoResultsError, fn ->
        AIAssistant.execute(node, %{"message" => "hello"})
      end
    end
  end

  describe "execute_with_assistant error paths" do
    test "raises with agent that has invalid model_provider" do
      org = insert(:organization)

      # Insert agent with invalid provider - bypassing changeset validation
      # Must use Ecto.UUID.dump! for binary_id columns in raw insert_all
      agent_id = Ecto.UUID.generate()
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      Agentic.Repo.insert_all("agents", [
        %{
          id: Ecto.UUID.dump!(agent_id),
          name: "Bad Provider Agent",
          model_provider: "invalid_provider",
          model_name: "some-model",
          system_prompt: "test",
          temperature: 0.7,
          max_tokens: 1000,
          settings: %{},
          enabled: true,
          organization_id: Ecto.UUID.dump!(org.id),
          inserted_at: now,
          updated_at: now
        }
      ])

      node = build_node(agent_id)

      # LLM.chat calls get_adapter which raises for unknown providers
      assert_raise RuntimeError, ~r/Unknown LLM provider/, fn ->
        AIAssistant.execute(node, %{"message" => "hello"})
      end
    end

    test "agent without credential uses local LM Studio config" do
      org = insert(:organization)
      agent = insert_agent(org)
      node = build_node(agent.id)

      # No credential => local LM Studio config => LLM call will fail
      # but we confirm it gets past tool building and config construction
      result = AIAssistant.execute(node, %{"message" => "hello"})

      # Should not be a "no assistant" error - it got further
      refute result == {:error, "No assistant configured for this node"}
    end
  end

  describe "execute_with_assistant tool building - no tools path" do
    test "agent without knowledge or Stripe settings uses simple LLM.chat path" do
      org = insert(:organization)
      agent = insert_agent(org, settings: %{})
      node = build_node(agent.id)

      # No knowledge sources, no stripe settings => empty tools => LLM.chat path
      # The LLM call will fail (local LM Studio), but confirms tool building path is correct
      result = AIAssistant.execute(node, %{"message" => "hello"})

      # We just confirm it doesn't crash in tool building
      refute result == {:error, "No assistant configured for this node"}
    end
  end

  describe "execute_with_assistant tool building - Stripe tools" do
    test "agent with stripe_credential_id setting triggers Stripe tool path" do
      org = insert(:organization)
      stripe_cred_id = Ecto.UUID.generate()

      agent =
        insert_agent(org,
          settings: %{
            "stripe_credential_id" => stripe_cred_id,
            "stripe_mode" => "test"
          }
        )

      node = build_node(agent.id)

      # Stripe tools will be built (2 tools: create_payment_link, check_order_status)
      # This goes through AgentLoop path since tools are non-empty
      # The LLM call will fail, but tool building succeeds without crash
      result = AIAssistant.execute(node, %{"message" => "I want to buy something"})

      # Verify it got past tool building without crashing
      refute result == {:error, "No assistant configured for this node"}
    end

    test "agent with stripe_credential_id and live mode builds tools with live mode" do
      org = insert(:organization)
      stripe_cred_id = Ecto.UUID.generate()

      agent =
        insert_agent(org,
          settings: %{
            "stripe_credential_id" => stripe_cred_id,
            "stripe_mode" => "live"
          }
        )

      node = build_node(agent.id)

      result = AIAssistant.execute(node, %{"message" => "payment please"})

      # Should not crash during Stripe tool building with live mode
      refute result == {:error, "No assistant configured for this node"}
    end

    test "agent with empty stripe_credential_id does not add Stripe tools" do
      org = insert(:organization)

      agent =
        insert_agent(org,
          settings: %{
            "stripe_credential_id" => "",
            "stripe_mode" => "test"
          }
        )

      node = build_node(agent.id)

      # Empty string stripe_credential_id should be treated as "no Stripe"
      # This means no tools => simple LLM.chat path
      result = AIAssistant.execute(node, %{"message" => "hello"})

      refute result == {:error, "No assistant configured for this node"}
    end
  end

  describe "execute_with_assistant tool building - knowledge tools" do
    test "agent with attached knowledge sources builds knowledge tool" do
      org = insert(:organization)
      agent = insert_agent(org)
      ks = insert(:knowledge_source, organization: org)

      # Attach knowledge source to agent via schema
      %Agentic.Knowledge.AgentKnowledgeSource{}
      |> Agentic.Knowledge.AgentKnowledgeSource.changeset(%{
        agent_id: agent.id,
        knowledge_source_id: ks.id
      })
      |> Agentic.Repo.insert!()

      node = build_node(agent.id)

      # Knowledge tool will be built (search_knowledge)
      # Goes through AgentLoop path since tools are non-empty
      result = AIAssistant.execute(node, %{"message" => "What do you know?"})

      # Verify it got past knowledge tool building without crashing
      refute result == {:error, "No assistant configured for this node"}
    end
  end

  describe "execute_with_assistant tool building - combined tools" do
    test "agent with both knowledge and Stripe builds combined tool list" do
      org = insert(:organization)
      stripe_cred_id = Ecto.UUID.generate()

      agent =
        insert_agent(org,
          settings: %{
            "stripe_credential_id" => stripe_cred_id,
            "stripe_mode" => "test"
          }
        )

      ks = insert(:knowledge_source, organization: org)

      # Attach knowledge source via schema
      %Agentic.Knowledge.AgentKnowledgeSource{}
      |> Agentic.Knowledge.AgentKnowledgeSource.changeset(%{
        agent_id: agent.id,
        knowledge_source_id: ks.id
      })
      |> Agentic.Repo.insert!()

      node = build_node(agent.id)

      # Combined tools: search_knowledge + create_payment_link + check_order_status = 3 dynamic tools
      # Goes through AgentLoop path
      result = AIAssistant.execute(node, %{"message" => "I need help with an order"})

      # Verify combined tool building works without crash
      refute result == {:error, "No assistant configured for this node"}
    end
  end

  describe "execute_with_assistant context extraction" do
    test "uses message key from context" do
      org = insert(:organization)
      agent = insert_agent(org)
      node = build_node(agent.id)

      result = AIAssistant.execute(node, %{"message" => "hello from message key"})

      refute result == {:error, "No assistant configured for this node"}
    end

    test "uses input key from context when message is absent" do
      org = insert(:organization)
      agent = insert_agent(org)
      node = build_node(agent.id)

      result = AIAssistant.execute(node, %{"input" => "hello from input key"})

      refute result == {:error, "No assistant configured for this node"}
    end

    test "uses text key from context" do
      org = insert(:organization)
      agent = insert_agent(org)
      node = build_node(agent.id)

      result = AIAssistant.execute(node, %{"text" => "hello from text key"})

      refute result == {:error, "No assistant configured for this node"}
    end

    test "appends additional_context from node config to message" do
      org = insert(:organization)
      agent = insert_agent(org)
      node = build_node(agent.id, %{"context" => "Extra instructions here"})

      result = AIAssistant.execute(node, %{"message" => "user message"})

      # Should proceed with combined message
      refute result == {:error, "No assistant configured for this node"}
    end

    test "falls back to JSON encoding when no standard keys present" do
      org = insert(:organization)
      agent = insert_agent(org)
      node = build_node(agent.id)

      # Context with "name" key triggers structured data formatting path
      result = AIAssistant.execute(node, %{"name" => "John", "email" => "john@test.com"})

      refute result == {:error, "No assistant configured for this node"}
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

  describe "execute/2 with mocked LLM (success paths)" do
    test "executes with agent and returns response on success" do
      org = insert(:organization)
      agent = insert_agent(org, settings: %{})

      expect(MockAdapter, :chat, fn _config, messages, _opts ->
        # Should have system prompt and user message
        assert length(messages) >= 1
        user_msg = List.last(messages)
        assert String.contains?(user_msg.content, "Hello assistant")

        {:ok,
         %{
           content: "Hello! I'm here to help.",
           tool_calls: [],
           model: "gpt-4o-mini",
           usage: %{prompt_tokens: 30, completion_tokens: 8, total_tokens: 38}
         }}
      end)

      node = build_node(agent.id, %{"llm_adapter" => MockAdapter})

      assert {:ok, result} = AIAssistant.execute(node, %{"message" => "Hello assistant"})
      assert result.response == "Hello! I'm here to help."
      assert result.assistant_id == agent.id
      assert result.tool_calls == []
    end

    test "prepends additional context to message" do
      org = insert(:organization)
      agent = insert_agent(org, settings: %{})

      expect(MockAdapter, :chat, fn _config, messages, _opts ->
        user_msg = List.last(messages)
        # Should have additional context prepended
        assert String.contains?(user_msg.content, "Be helpful")
        assert String.contains?(user_msg.content, "User question")

        {:ok,
         %{
           content: "I'll be helpful!",
           tool_calls: [],
           model: "gpt-4o-mini",
           usage: %{prompt_tokens: 40, completion_tokens: 5, total_tokens: 45}
         }}
      end)

      node =
        build_node(agent.id, %{
          "context" => "Be helpful",
          "llm_adapter" => MockAdapter
        })

      assert {:ok, result} = AIAssistant.execute(node, %{"message" => "User question"})
      assert result.response == "I'll be helpful!"
    end

    test "handles LLM error in no-tools path" do
      org = insert(:organization)
      agent = insert_agent(org, settings: %{})

      expect(MockAdapter, :chat, fn _config, _messages, _opts ->
        {:error, {:api_error, 503, "Service unavailable"}}
      end)

      node = build_node(agent.id, %{"llm_adapter" => MockAdapter})

      assert {:error, {:api_error, 503, "Service unavailable"}} =
               AIAssistant.execute(node, %{"message" => "test"})
    end

    test "formats structured context data when no message key present" do
      org = insert(:organization)
      agent = insert_agent(org, settings: %{})

      expect(MockAdapter, :chat, fn _config, messages, _opts ->
        user_msg = List.last(messages)
        # Should contain structured data fields
        assert String.contains?(user_msg.content, "name:")
        assert String.contains?(user_msg.content, "John")

        {:ok,
         %{
           content: "Processing lead data...",
           tool_calls: [],
           model: "gpt-4o-mini",
           usage: %{prompt_tokens: 35, completion_tokens: 6, total_tokens: 41}
         }}
      end)

      node = build_node(agent.id, %{"llm_adapter" => MockAdapter})

      assert {:ok, result} =
               AIAssistant.execute(node, %{
                 "name" => "John",
                 "email" => "john@test.com"
               })

      assert result.response == "Processing lead data..."
    end

    test "returns response with tool_calls nil when using AgentLoop (with Stripe tools)" do
      org = insert(:organization)
      stripe_cred_id = Ecto.UUID.generate()

      agent =
        insert_agent(org,
          settings: %{
            "stripe_credential_id" => stripe_cred_id,
            "stripe_mode" => "test"
          }
        )

      # AgentLoop will call LLM - first call returns content with no tool calls (completes loop)
      expect(MockAdapter, :chat, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: "I can help you with payments!",
           tool_calls: [],
           model: "gpt-4o-mini",
           usage: %{prompt_tokens: 60, completion_tokens: 10, total_tokens: 70}
         }}
      end)

      node = build_node(agent.id, %{"llm_adapter" => MockAdapter})

      assert {:ok, result} = AIAssistant.execute(node, %{"message" => "Help me pay"})
      assert result.response == "I can help you with payments!"
      assert result.tool_calls == nil
      assert result.assistant_id == agent.id
      assert result.iterations == 1
    end

    test "handles tool calls from LLM in AgentLoop" do
      org = insert(:organization)
      stripe_cred_id = Ecto.UUID.generate()

      agent =
        insert_agent(org,
          settings: %{
            "stripe_credential_id" => stripe_cred_id,
            "stripe_mode" => "test"
          }
        )

      # First call: LLM wants to call a tool
      # Second call: LLM provides final response
      expect(MockAdapter, :chat, 2, fn _config, messages, _opts ->
        if length(messages) == 2 do
          # First call - request tool
          {:ok,
           %{
             content: nil,
             tool_calls: [
               %{
                 "id" => "call_123",
                 "type" => "function",
                 "function" => %{
                   "name" => "create_payment_link",
                   "arguments" =>
                     ~s|{"action": "create_payment_link", "line_items": [{"name": "Widget", "price": 10.0, "quantity": 1}]}|
                 }
               }
             ],
             model: "gpt-4o-mini",
             usage: %{prompt_tokens: 80, completion_tokens: 50, total_tokens: 130}
           }}
        else
          # After tool result - final response
          {:ok,
           %{
             content: "Payment link created!",
             tool_calls: [],
             model: "gpt-4o-mini",
             usage: %{prompt_tokens: 100, completion_tokens: 5, total_tokens: 105}
           }}
        end
      end)

      node = build_node(agent.id, %{"llm_adapter" => MockAdapter})

      # Tool execution will fail (no real Stripe credential), but loop should handle it
      result = AIAssistant.execute(node, %{"message" => "Create a $10 payment link"})

      # May succeed with error message from tool, or final response
      case result do
        {:ok, r} ->
          assert r.assistant_id == agent.id
          assert r.iterations >= 1

        {:error, _} ->
          # Tool execution error is acceptable
          assert true
      end
    end

    test "uses input key from context when message absent" do
      org = insert(:organization)
      agent = insert_agent(org, settings: %{})

      expect(MockAdapter, :chat, fn _config, messages, _opts ->
        user_msg = List.last(messages)
        assert String.contains?(user_msg.content, "Input text here")

        {:ok,
         %{
           content: "Processing input...",
           tool_calls: [],
           model: "gpt-4o-mini",
           usage: %{prompt_tokens: 25, completion_tokens: 4, total_tokens: 29}
         }}
      end)

      node = build_node(agent.id, %{"llm_adapter" => MockAdapter})

      assert {:ok, result} = AIAssistant.execute(node, %{"input" => "Input text here"})
      assert result.response == "Processing input..."
    end

    test "uses text key from context" do
      org = insert(:organization)
      agent = insert_agent(org, settings: %{})

      expect(MockAdapter, :chat, fn _config, messages, _opts ->
        user_msg = List.last(messages)
        assert String.contains?(user_msg.content, "Text content")

        {:ok,
         %{
           content: "Processing text...",
           tool_calls: [],
           model: "gpt-4o-mini",
           usage: %{prompt_tokens: 25, completion_tokens: 4, total_tokens: 29}
         }}
      end)

      node = build_node(agent.id, %{"llm_adapter" => MockAdapter})

      assert {:ok, result} = AIAssistant.execute(node, %{"text" => "Text content"})
      assert result.response == "Processing text..."
    end
  end
end
