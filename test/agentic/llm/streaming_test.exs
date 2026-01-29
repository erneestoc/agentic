defmodule Agentic.LLM.StreamingTest do
  use ExUnit.Case, async: true

  alias Agentic.LLM.Streaming

  describe "SSE parsing" do
    test "parses SSE events and extracts tokens from OpenAI format" do
      # Simulate OpenAI SSE chunks
      chunk1 = ~s(data: {"choices":[{"delta":{"content":"Hello"}}]}\n\n)
      chunk2 = ~s(data: {"choices":[{"delta":{"content":" world"}}]}\n\n)
      chunk3 = ~s(data: [DONE]\n\n)

      callback = fn
        {:token, text} -> send(self(), {:token, text})
        _ -> :ok
      end

      # Parse chunks through internal functions
      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      state = Streaming.parse_sse_chunk(chunk1, state, callback, :openai)
      assert_received {:token, "Hello"}
      assert state.content == "Hello"

      state = Streaming.parse_sse_chunk(chunk2, state, callback, :openai)
      assert_received {:token, " world"}
      assert state.content == "Hello world"

      _state = Streaming.parse_sse_chunk(chunk3, state, callback, :openai)
      refute_received {:token, _}
    end

    test "parses SSE events from Anthropic format" do
      chunk = ~s(data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi"}}\n\n)

      callback = fn
        {:token, text} -> send(self(), {:token, text})
        _ -> :ok
      end

      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}
      state = Streaming.parse_sse_chunk(chunk, state, callback, :anthropic)

      assert_received {:token, "Hi"}
      assert state.content == "Hi"
    end

    test "handles incomplete SSE chunks across boundaries" do
      # First chunk ends mid-event
      chunk1 = ~s(data: {"choices":[{"delta":{"content":"part)
      chunk2 = ~s(ial"}}]}\n\n)

      callback = fn {:token, text} -> send(self(), {:token, text}); _ -> :ok end
      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      state = Streaming.parse_sse_chunk(chunk1, state, callback, :openai)
      refute_received {:token, _}
      assert state.buffer != ""

      state = Streaming.parse_sse_chunk(chunk2, state, callback, :openai)
      assert_received {:token, "partial"}
      assert state.content == "partial"
    end

    test "extracts finish_reason from OpenAI events" do
      chunk = ~s(data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n)

      callback = fn _ -> :ok end
      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      state = Streaming.parse_sse_chunk(chunk, state, callback, :openai)
      assert state.finish_reason == "stop"
    end

    test "accumulates multiple tokens into full content" do
      chunks = [
        ~s(data: {"choices":[{"delta":{"content":"The"}}]}\n\n),
        ~s(data: {"choices":[{"delta":{"content":" quick"}}]}\n\n),
        ~s(data: {"choices":[{"delta":{"content":" brown"}}]}\n\n),
        ~s(data: {"choices":[{"delta":{"content":" fox"}}]}\n\n)
      ]

      callback = fn {:token, text} -> send(self(), {:token, text}); _ -> :ok end
      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      final_state = Enum.reduce(chunks, state, fn chunk, acc ->
        Streaming.parse_sse_chunk(chunk, acc, callback, :openai)
      end)

      assert final_state.content == "The quick brown fox"
      assert_received {:token, "The"}
      assert_received {:token, " quick"}
      assert_received {:token, " brown"}
      assert_received {:token, " fox"}
    end

    test "handles Anthropic message_delta with stop_reason" do
      chunk = ~s(data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":50}}\n\n)

      callback = fn _ -> :ok end
      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      state = Streaming.parse_sse_chunk(chunk, state, callback, :anthropic)
      assert state.finish_reason == "end_turn"
      assert state.usage == %{"output_tokens" => 50}
    end

    test "handles Anthropic message_start event" do
      chunk = ~s(data: {"type":"message_start","message":{"usage":{"input_tokens":100}}}\n\n)

      callback = fn _ -> :ok end
      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      state = Streaming.parse_sse_chunk(chunk, state, callback, :anthropic)
      assert state.usage == %{"input_tokens" => 100}
    end

    test "ignores malformed JSON in SSE data" do
      chunk = ~s(data: {invalid json}\n\n)

      callback = fn {:token, text} -> send(self(), {:token, text}); _ -> :ok end
      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      state = Streaming.parse_sse_chunk(chunk, state, callback, :openai)
      # Should not crash, state unchanged
      assert state.content == ""
      refute_received {:token, _}
    end

    test "handles empty delta content" do
      chunk = ~s(data: {"choices":[{"delta":{"content":""}}]}\n\n)

      callback = fn {:token, text} -> send(self(), {:token, text}); _ -> :ok end
      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      state = Streaming.parse_sse_chunk(chunk, state, callback, :openai)
      # Empty content should not emit token
      refute_received {:token, _}
      assert state.content == ""
    end

    test "handles OpenAI usage in final event" do
      chunk = ~s(data: {"choices":[{"delta":{}}],"usage":{"prompt_tokens":10,"completion_tokens":20}}\n\n)

      callback = fn _ -> :ok end
      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      state = Streaming.parse_sse_chunk(chunk, state, callback, :openai)
      assert state.usage == %{"prompt_tokens" => 10, "completion_tokens" => 20}
    end
  end

  describe "tool call accumulation" do
    test "accumulates tool call deltas from OpenAI format" do
      # Tool calls come in incremental deltas
      chunk1 = ~s(data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_123","function":{"name":"get_weather"}}]}}]}\n\n)
      chunk2 = ~s(data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{\\"city\\""}}]}}]}\n\n)
      chunk3 = ~s(data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":":\\"NYC\\"}"}}]}}]}\n\n)

      tool_calls_received = []
      callback = fn
        {:tool_call, tc} -> send(self(), {:tool_call, tc})
        _ -> :ok
      end

      state = %{buffer: "", content: "", tool_calls: [], finish_reason: nil, usage: nil}

      state = Streaming.parse_sse_chunk(chunk1, state, callback, :openai)
      state = Streaming.parse_sse_chunk(chunk2, state, callback, :openai)
      state = Streaming.parse_sse_chunk(chunk3, state, callback, :openai)

      # Should have received tool_call event when complete
      assert_received {:tool_call, tool_call}
      assert tool_call.id == "call_123"
      assert tool_call.name == "get_weather"
      assert tool_call.arguments =~ "NYC"
    end
  end
end
