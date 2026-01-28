defmodule Agentic.Integrations.Slack.AdapterTest do
  use ExUnit.Case, async: true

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
end
