defmodule Agentic.Executions.AgentLoopTest do
  use Agentic.DataCase, async: true

  import Mox

  alias Agentic.Executions.AgentLoop
  alias Agentic.Agents.Agent

  # Setup Mox for this test
  setup :verify_on_exit!

  describe "run/3" do
    setup do
      org = insert(:organization)
      agent = build_agent(org)
      %{agent: agent, org: org}
    end

    test "returns result when LLM produces final response (no tool calls)", %{agent: agent} do
      # Mock LLM response with no tool calls (final response)
      expect(Agentic.LLM.MockAdapter, :chat, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: "The answer is 42.",
           tool_calls: [],
           usage: %{prompt_tokens: 10, completion_tokens: 20, total_tokens: 30}
         }}
      end)

      messages = [%{role: "user", content: "What is the answer?"}]

      assert {:ok, result} = AgentLoop.run(agent, messages, adapter: Agentic.LLM.MockAdapter)
      assert result.response == "The answer is 42."
      assert result.stop_reason == :complete
      assert result.iterations == 1
      assert result.token_usage.total_tokens == 30
      assert is_nil(result.error)
    end

    test "stops at max iterations limit", %{agent: agent} do
      # Mock LLM to always return tool calls (never complete)
      expect(Agentic.LLM.MockAdapter, :chat, 3, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: nil,
           tool_calls: [%{id: "call_1", function: %{name: "dummy", arguments: "{}"}}],
           usage: %{prompt_tokens: 10, completion_tokens: 20, total_tokens: 30}
         }}
      end)

      messages = [%{role: "user", content: "Do something"}]

      assert {:ok, result} =
               AgentLoop.run(agent, messages,
                 adapter: Agentic.LLM.MockAdapter,
                 max_iterations: 3
               )

      assert result.stop_reason == :max_iterations
      assert result.iterations == 3
      assert is_nil(result.response)
    end

    test "stops when cost cap is exceeded", %{agent: agent} do
      # Mock LLM to return high token usage
      expect(Agentic.LLM.MockAdapter, :chat, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: nil,
           tool_calls: [%{id: "call_1", function: %{name: "dummy", arguments: "{}"}}],
           usage: %{prompt_tokens: 500, completion_tokens: 500, total_tokens: 1000}
         }}
      end)

      messages = [%{role: "user", content: "Do something expensive"}]

      # Cost cap of 1000 tokens, 90% threshold = 900, first call uses 1000
      # After first iteration, tracker has 1000 tokens which exceeds 900 (90% of 1000)
      assert {:ok, result} =
               AgentLoop.run(agent, messages,
                 adapter: Agentic.LLM.MockAdapter,
                 cost_cap_tokens: 1000
               )

      assert result.stop_reason == :cost_cap
      assert result.iterations == 1
      assert result.token_usage.total_tokens == 1000
    end

    test "returns error when LLM call fails", %{agent: agent} do
      expect(Agentic.LLM.MockAdapter, :chat, fn _config, _messages, _opts ->
        {:error, "API rate limit exceeded"}
      end)

      messages = [%{role: "user", content: "Hello"}]

      assert {:ok, result} = AgentLoop.run(agent, messages, adapter: Agentic.LLM.MockAdapter)
      assert result.stop_reason == :error
      assert result.error == "API rate limit exceeded"
    end

    test "result structure contains all expected fields", %{agent: agent} do
      expect(Agentic.LLM.MockAdapter, :chat, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: "Final answer",
           tool_calls: [],
           usage: %{prompt_tokens: 15, completion_tokens: 25, total_tokens: 40}
         }}
      end)

      messages = [%{role: "user", content: "Test"}]

      {:ok, result} = AgentLoop.run(agent, messages, adapter: Agentic.LLM.MockAdapter)

      # Check all expected fields exist
      assert Map.has_key?(result, :response)
      assert Map.has_key?(result, :messages)
      assert Map.has_key?(result, :token_usage)
      assert Map.has_key?(result, :iterations)
      assert Map.has_key?(result, :stop_reason)
      assert Map.has_key?(result, :error)

      # Check token_usage structure
      assert Map.has_key?(result.token_usage, :input_tokens)
      assert Map.has_key?(result.token_usage, :output_tokens)
      assert Map.has_key?(result.token_usage, :total_tokens)
      assert Map.has_key?(result.token_usage, :duration_ms)
    end

    test "messages include system prompt when agent has one", %{org: org} do
      agent = build_agent(org, system_prompt: "You are a helpful assistant.")

      expect(Agentic.LLM.MockAdapter, :chat, fn _config, messages, _opts ->
        # Verify system prompt is first message
        assert length(messages) >= 2
        [system_msg | _rest] = messages
        assert system_msg.role == "system"
        assert system_msg.content == "You are a helpful assistant."

        {:ok,
         %{
           content: "Hello!",
           tool_calls: [],
           usage: %{prompt_tokens: 10, completion_tokens: 10, total_tokens: 20}
         }}
      end)

      messages = [%{role: "user", content: "Hi"}]
      assert {:ok, _result} = AgentLoop.run(agent, messages, adapter: Agentic.LLM.MockAdapter)
    end

    test "no cost cap when cost_cap_tokens is nil", %{agent: agent} do
      # Mock to return 5 iterations before completing
      expect(Agentic.LLM.MockAdapter, :chat, 5, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: nil,
           tool_calls: [%{id: "call_1", function: %{name: "dummy", arguments: "{}"}}],
           usage: %{prompt_tokens: 1000, completion_tokens: 1000, total_tokens: 2000}
         }}
      end)

      # Final call with no tool calls
      expect(Agentic.LLM.MockAdapter, :chat, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: "Done after many tokens",
           tool_calls: [],
           usage: %{prompt_tokens: 100, completion_tokens: 100, total_tokens: 200}
         }}
      end)

      messages = [%{role: "user", content: "Test"}]

      # No cost cap, but max iterations of 6
      {:ok, result} =
        AgentLoop.run(agent, messages,
          adapter: Agentic.LLM.MockAdapter,
          max_iterations: 10,
          cost_cap_tokens: nil
        )

      assert result.stop_reason == :complete
      assert result.iterations == 6
      # 5*2000 + 200
      assert result.token_usage.total_tokens == 10200
    end

    test "iteration limit check happens before LLM call", %{agent: agent} do
      # With max_iterations: 2, we should see exactly 2 LLM calls
      expect(Agentic.LLM.MockAdapter, :chat, 2, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: nil,
           tool_calls: [%{id: "call_1", function: %{name: "dummy", arguments: "{}"}}],
           usage: %{prompt_tokens: 10, completion_tokens: 10, total_tokens: 20}
         }}
      end)

      messages = [%{role: "user", content: "Test"}]

      {:ok, result} =
        AgentLoop.run(agent, messages,
          adapter: Agentic.LLM.MockAdapter,
          max_iterations: 2
        )

      assert result.stop_reason == :max_iterations
      assert result.iterations == 2
    end

    test "cost cap check happens before LLM call", %{agent: agent} do
      # First call uses 900 tokens (at 90% threshold of 1000)
      expect(Agentic.LLM.MockAdapter, :chat, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: nil,
           tool_calls: [%{id: "call_1", function: %{name: "dummy", arguments: "{}"}}],
           usage: %{prompt_tokens: 450, completion_tokens: 450, total_tokens: 900}
         }}
      end)

      messages = [%{role: "user", content: "Test"}]

      # After first call with 900 tokens, we're at 90% of 1000 cap
      {:ok, result} =
        AgentLoop.run(agent, messages,
          adapter: Agentic.LLM.MockAdapter,
          cost_cap_tokens: 1000
        )

      assert result.stop_reason == :cost_cap
      assert result.iterations == 1
    end
  end

  describe "run_with_config/3" do
    test "creates agent from config and runs loop" do
      expect(Agentic.LLM.MockAdapter, :chat, fn _config, _messages, _opts ->
        {:ok,
         %{
           content: "Response from config-based agent",
           tool_calls: [],
           usage: %{prompt_tokens: 10, completion_tokens: 20, total_tokens: 30}
         }}
      end)

      config = %{
        provider: "openai_compatible",
        model: "gpt-4o",
        api_key: "test-key",
        temperature: 0.5
      }

      messages = [%{role: "user", content: "Hello"}]

      assert {:ok, result} =
               AgentLoop.run_with_config(config, messages, adapter: Agentic.LLM.MockAdapter)

      assert result.response == "Response from config-based agent"
      assert result.stop_reason == :complete
    end
  end

  # Helper to build agent struct for testing
  defp build_agent(org, opts \\ []) do
    %Agent{
      id: Ecto.UUID.generate(),
      name: Keyword.get(opts, :name, "Test Agent"),
      model_provider: "openai_compatible",
      model_name: "gpt-4o-mini",
      temperature: Keyword.get(opts, :temperature, 0.7),
      max_tokens: Keyword.get(opts, :max_tokens, 1000),
      system_prompt: Keyword.get(opts, :system_prompt),
      settings: %{"api_key" => "test-key"},
      enabled: true,
      organization_id: org.id
    }
  end
end
