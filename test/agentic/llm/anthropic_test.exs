defmodule Agentic.LLM.AnthropicTest do
  use ExUnit.Case, async: true

  alias Agentic.LLM.Anthropic

  setup do
    bypass = Bypass.open()
    {:ok, bypass: bypass, base_url: "http://localhost:#{bypass.port}"}
  end

  describe "chat/3 - successful response" do
    test "returns parsed text response", %{bypass: bypass, base_url: base_url} do
      Bypass.expect_once(bypass, "POST", "/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        request = Jason.decode!(body)

        # Verify request structure
        assert request["model"] == "claude-3-haiku-20240307"
        assert length(request["messages"]) == 1
        assert request["max_tokens"] == 4096

        # Verify headers
        assert Plug.Conn.get_req_header(conn, "x-api-key") == ["test-api-key"]
        assert Plug.Conn.get_req_header(conn, "anthropic-version") == ["2023-06-01"]

        response = %{
          "content" => [
            %{"type" => "text", "text" => "Hello! How can I help you?"}
          ],
          "model" => "claude-3-haiku-20240307",
          "usage" => %{
            "input_tokens" => 10,
            "output_tokens" => 8
          }
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      config = %{api_key: "test-api-key", model: "claude-3-haiku-20240307", base_url: base_url}
      messages = [%{role: "user", content: "Hello"}]

      assert {:ok, result} = Anthropic.chat(config, messages)
      assert result.content == "Hello! How can I help you?"
      assert result.model == "claude-3-haiku-20240307"
      assert result.usage.prompt_tokens == 10
      assert result.usage.completion_tokens == 8
      assert result.usage.total_tokens == 18
      assert result.tool_calls == []
    end

    test "handles system messages correctly", %{bypass: bypass, base_url: base_url} do
      Bypass.expect_once(bypass, "POST", "/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        request = Jason.decode!(body)

        # System messages should be extracted to top-level system field
        assert request["system"] == "You are a helpful assistant."
        # Only non-system messages should be in messages array
        assert length(request["messages"]) == 1
        assert hd(request["messages"])["role"] == "user"

        response = %{
          "content" => [%{"type" => "text", "text" => "I am ready to help."}],
          "model" => "claude-3-haiku-20240307",
          "usage" => %{"input_tokens" => 15, "output_tokens" => 6}
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      config = %{api_key: "test-key", model: "claude-3-haiku-20240307", base_url: base_url}

      messages = [
        %{role: "system", content: "You are a helpful assistant."},
        %{role: "user", content: "Help me"}
      ]

      assert {:ok, result} = Anthropic.chat(config, messages)
      assert result.content == "I am ready to help."
    end

    test "handles tool use response", %{bypass: bypass, base_url: base_url} do
      Bypass.expect_once(bypass, "POST", "/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        request = Jason.decode!(body)

        # Verify tools were sent
        assert length(request["tools"]) == 1
        tool = hd(request["tools"])
        assert tool["name"] == "get_weather"

        response = %{
          "content" => [
            %{
              "type" => "tool_use",
              "id" => "toolu_abc123",
              "name" => "get_weather",
              "input" => %{"location" => "San Francisco"}
            }
          ],
          "model" => "claude-3-haiku-20240307",
          "usage" => %{"input_tokens" => 20, "output_tokens" => 15}
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      config = %{api_key: "test-key", model: "claude-3-haiku-20240307", base_url: base_url}
      messages = [%{role: "user", content: "What is the weather in SF?"}]

      tools = [
        %{
          function: %{
            name: "get_weather",
            description: "Get current weather",
            parameters: %{
              "type" => "object",
              "properties" => %{
                "location" => %{"type" => "string"}
              }
            }
          }
        }
      ]

      assert {:ok, result} = Anthropic.chat(config, messages, tools: tools)
      assert result.content == nil
      assert length(result.tool_calls) == 1

      tool_call = hd(result.tool_calls)
      assert tool_call["id"] == "toolu_abc123"
      assert tool_call["function"]["name"] == "get_weather"
      assert Jason.decode!(tool_call["function"]["arguments"]) == %{"location" => "San Francisco"}
    end

    test "passes temperature option", %{bypass: bypass, base_url: base_url} do
      Bypass.expect_once(bypass, "POST", "/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        request = Jason.decode!(body)

        assert request["temperature"] == 0.5

        response = %{
          "content" => [%{"type" => "text", "text" => "ok"}],
          "model" => "claude-3-haiku-20240307",
          "usage" => %{"input_tokens" => 5, "output_tokens" => 1}
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      config = %{api_key: "test-key", model: "claude-3-haiku-20240307", base_url: base_url}
      messages = [%{role: "user", content: "Hi"}]

      assert {:ok, _} = Anthropic.chat(config, messages, temperature: 0.5)
    end
  end

  describe "chat/3 - error handling" do
    test "returns error on 4xx response", %{bypass: bypass, base_url: base_url} do
      Bypass.expect_once(bypass, "POST", "/messages", fn conn ->
        error_body = %{
          "type" => "error",
          "error" => %{
            "type" => "authentication_error",
            "message" => "Invalid API key"
          }
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(401, Jason.encode!(error_body))
      end)

      config = %{api_key: "invalid-key", model: "claude-3-haiku-20240307", base_url: base_url}
      messages = [%{role: "user", content: "Hello"}]

      assert {:error, {:api_error, 401, _body}} = Anthropic.chat(config, messages)
    end

    test "returns error on 5xx response", %{bypass: bypass, base_url: base_url} do
      Bypass.expect(bypass, "POST", "/messages", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(500, Jason.encode!(%{"error" => "Internal server error"}))
      end)

      config = %{api_key: "test-key", model: "claude-3-haiku-20240307", base_url: base_url}
      messages = [%{role: "user", content: "Hello"}]

      assert {:error, {:api_error, 500, _body}} = Anthropic.chat(config, messages)
    end

    test "returns error on connection failure", %{bypass: bypass, base_url: base_url} do
      Bypass.down(bypass)

      config = %{api_key: "test-key", model: "claude-3-haiku-20240307", base_url: base_url}
      messages = [%{role: "user", content: "Hello"}]

      assert {:error, {:request_failed, _reason}} = Anthropic.chat(config, messages)
    end

    test "returns error on invalid response format", %{bypass: bypass, base_url: base_url} do
      Bypass.expect_once(bypass, "POST", "/messages", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"unexpected" => "format"}))
      end)

      config = %{api_key: "test-key", model: "claude-3-haiku-20240307", base_url: base_url}
      messages = [%{role: "user", content: "Hello"}]

      assert {:error, {:invalid_response, _}} = Anthropic.chat(config, messages)
    end

    test "returns error on 429 rate limit", %{bypass: bypass, base_url: base_url} do
      Bypass.expect(bypass, "POST", "/messages", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(429, Jason.encode!(%{"error" => %{"type" => "rate_limit_error"}}))
      end)

      config = %{api_key: "test-key", model: "claude-3-haiku-20240307", base_url: base_url}
      messages = [%{role: "user", content: "Hello"}]

      assert {:error, {:api_error, 429, _body}} = Anthropic.chat(config, messages)
    end
  end

  describe "chat/3 - message formatting" do
    test "handles string-keyed config", %{bypass: bypass, base_url: base_url} do
      Bypass.expect_once(bypass, "POST", "/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        request = Jason.decode!(body)
        assert request["model"] == "claude-3-haiku-20240307"

        response = %{
          "content" => [%{"type" => "text", "text" => "ok"}],
          "model" => "claude-3-haiku-20240307",
          "usage" => %{"input_tokens" => 5, "output_tokens" => 1}
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      config = %{
        "api_key" => "test-key",
        "model" => "claude-3-haiku-20240307",
        "base_url" => base_url
      }

      messages = [%{"role" => "user", "content" => "Hello"}]

      assert {:ok, _result} = Anthropic.chat(config, messages)
    end

    test "formats custom max_tokens option", %{bypass: bypass, base_url: base_url} do
      Bypass.expect_once(bypass, "POST", "/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        request = Jason.decode!(body)
        assert request["max_tokens"] == 1024

        response = %{
          "content" => [%{"type" => "text", "text" => "ok"}],
          "model" => "claude-3-haiku-20240307",
          "usage" => %{"input_tokens" => 5, "output_tokens" => 1}
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      config = %{api_key: "test-key", model: "claude-3-haiku-20240307", base_url: base_url}
      messages = [%{role: "user", content: "Hello"}]

      assert {:ok, _} = Anthropic.chat(config, messages, max_tokens: 1024)
    end
  end
end
