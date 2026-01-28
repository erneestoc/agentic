defmodule Agentic.Integrations.Slack.AdapterTest do
  # async: false because Bypass tests modify global :agentic config
  use ExUnit.Case, async: false

  alias Agentic.Integrations.Slack.Adapter

  describe "parse_event/1" do
    test "parses a message event" do
      event = %{
        "type" => "message",
        "channel" => "C1234567890",
        "user" => "U1234567890",
        "text" => "Hello from Slack",
        "ts" => "1234567890.123456",
        "thread_ts" => nil
      }

      assert {:ok, parsed} = Adapter.parse_event(event)
      assert parsed.type == "message"
      assert parsed.channel == "C1234567890"
      assert parsed.user == "U1234567890"
      assert parsed.text == "Hello from Slack"
      assert parsed.ts == "1234567890.123456"
      assert parsed.thread_ts == nil
    end

    test "parses an app_mention event" do
      event = %{
        "type" => "app_mention",
        "channel" => "C9876543210",
        "user" => "U9876543210",
        "text" => "<@U_BOT> help me",
        "ts" => "1234567890.654321",
        "thread_ts" => "1234567890.000001"
      }

      assert {:ok, parsed} = Adapter.parse_event(event)
      assert parsed.type == "app_mention"
      assert parsed.channel == "C9876543210"
      assert parsed.thread_ts == "1234567890.000001"
    end

    test "returns error for event without type" do
      assert {:error, :invalid_event} = Adapter.parse_event(%{"channel" => "C123"})
    end

    test "returns error for non-map input" do
      assert {:error, :invalid_event} = Adapter.parse_event("not a map")
      assert {:error, :invalid_event} = Adapter.parse_event(nil)
    end

    test "handles event with missing optional fields" do
      event = %{"type" => "reaction_added"}

      assert {:ok, parsed} = Adapter.parse_event(event)
      assert parsed.type == "reaction_added"
      assert parsed.channel == nil
      assert parsed.user == nil
      assert parsed.text == nil
    end
  end

  describe "verify_signature/4" do
    test "verifies valid signature" do
      signing_secret = "test_signing_secret_123"
      timestamp = Integer.to_string(System.system_time(:second))
      raw_body = ~s({"type":"event_callback","event":{"type":"message"}})

      base_string = "v0:#{timestamp}:#{raw_body}"

      expected_mac =
        :crypto.mac(:hmac, :sha256, signing_secret, base_string)
        |> Base.encode16(case: :lower)

      signature = "v0=#{expected_mac}"

      assert :ok = Adapter.verify_signature(timestamp, signature, raw_body, signing_secret)
    end

    test "rejects invalid signature" do
      timestamp = Integer.to_string(System.system_time(:second))

      assert :error =
               Adapter.verify_signature(
                 timestamp,
                 "v0=invalid_hex_signature",
                 "body",
                 "secret"
               )
    end

    test "rejects stale timestamp (replay attack)" do
      signing_secret = "test_secret"
      # 10 minutes ago -- beyond the 5 minute threshold
      stale_timestamp = Integer.to_string(System.system_time(:second) - 600)
      raw_body = "test body"

      base_string = "v0:#{stale_timestamp}:#{raw_body}"

      mac =
        :crypto.mac(:hmac, :sha256, signing_secret, base_string)
        |> Base.encode16(case: :lower)

      signature = "v0=#{mac}"

      assert :error =
               Adapter.verify_signature(stale_timestamp, signature, raw_body, signing_secret)
    end

    test "rejects nil timestamp" do
      assert :error = Adapter.verify_signature(nil, "v0=abc", "body", "secret")
    end

    test "rejects non-numeric timestamp" do
      assert :error = Adapter.verify_signature("not_a_number", "v0=abc", "body", "secret")
    end
  end

  # Bypass tests for HTTP functions
  describe "post_message/4 with Bypass" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:agentic, :slack_api_url)
      Application.put_env(:agentic, :slack_api_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url do
          Application.put_env(:agentic, :slack_api_url, original_url)
        else
          Application.delete_env(:agentic, :slack_api_url)
        end
      end)

      config = %{"bot_token" => "xoxb-test-token"}

      {:ok, bypass: bypass, config: config}
    end

    test "posts message successfully", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["channel"] == "#general"
        assert decoded["text"] == "Hello, Slack!"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{"ok" => true, "ts" => "1234567890.123456", "channel" => "C12345"})
        )
      end)

      assert {:ok, %{"ok" => true, "ts" => _}} =
               Adapter.post_message(config, "#general", "Hello, Slack!")
    end

    test "includes blocks when provided", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert is_list(decoded["blocks"])
        assert length(decoded["blocks"]) == 1

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"ok" => true, "ts" => "123"}))
      end)

      blocks = [%{type: "section", text: %{type: "plain_text", text: "Hello"}}]
      assert {:ok, _} = Adapter.post_message(config, "#general", "fallback", blocks: blocks)
    end

    test "includes thread_ts for threaded replies", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["thread_ts"] == "1234567890.123456"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"ok" => true, "ts" => "123"}))
      end)

      assert {:ok, _} =
               Adapter.post_message(config, "#general", "Reply", thread_ts: "1234567890.123456")
    end

    test "returns error on Slack API error", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"ok" => false, "error" => "channel_not_found"}))
      end)

      assert {:error, {:slack_error, "channel_not_found"}} =
               Adapter.post_message(config, "#nonexistent", "Hello")
    end

    test "returns error on HTTP failure", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(500, Jason.encode!(%{"error" => "server_error"}))
      end)

      assert {:error, {:api_error, 500, _}} =
               Adapter.post_message(config, "#general", "Hello")
    end
  end
end
