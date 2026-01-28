defmodule Agentic.Integrations.SMS.AdapterTest do
  use ExUnit.Case, async: true

  alias Agentic.Integrations.SMS.Adapter

  describe "validate_e164/1" do
    test "accepts valid US number" do
      assert :ok = Adapter.validate_e164("+14155551234")
    end

    test "accepts valid UK number" do
      assert :ok = Adapter.validate_e164("+442071234567")
    end

    test "accepts valid short number" do
      assert :ok = Adapter.validate_e164("+12")
    end

    test "accepts maximum length E.164 number (15 digits)" do
      assert :ok = Adapter.validate_e164("+123456789012345")
    end

    test "rejects number without plus prefix" do
      assert {:error, :invalid_e164} = Adapter.validate_e164("14155551234")
    end

    test "rejects number starting with +0" do
      assert {:error, :invalid_e164} = Adapter.validate_e164("+0123456789")
    end

    test "rejects number that is too long" do
      assert {:error, :invalid_e164} = Adapter.validate_e164("+1234567890123456")
    end

    test "rejects empty string" do
      assert {:error, :invalid_e164} = Adapter.validate_e164("")
    end

    test "rejects nil" do
      assert {:error, :invalid_e164} = Adapter.validate_e164(nil)
    end

    test "rejects integer" do
      assert {:error, :invalid_e164} = Adapter.validate_e164(14_155_551_234)
    end

    test "rejects number with letters" do
      assert {:error, :invalid_e164} = Adapter.validate_e164("+1415abc1234")
    end

    test "rejects number with spaces" do
      assert {:error, :invalid_e164} = Adapter.validate_e164("+1 415 555 1234")
    end

    test "rejects plus sign only" do
      assert {:error, :invalid_e164} = Adapter.validate_e164("+")
    end
  end

  describe "parse_webhook/1" do
    test "parses valid Twilio SMS webhook" do
      params = %{
        "From" => "+14155551234",
        "To" => "+14155559999",
        "Body" => "Hello there!",
        "MessageSid" => "SM1234567890abcdef"
      }

      assert {:ok, message} = Adapter.parse_webhook(params)
      assert message.from == "+14155551234"
      assert message.to == "+14155559999"
      assert message.body == "Hello there!"
      assert message.message_sid == "SM1234567890abcdef"
    end

    test "rejects payload missing From" do
      params = %{
        "To" => "+14155559999",
        "Body" => "Hello",
        "MessageSid" => "SM123"
      }

      assert {:error, :invalid_payload} = Adapter.parse_webhook(params)
    end

    test "rejects payload missing To" do
      params = %{
        "From" => "+14155551234",
        "Body" => "Hello",
        "MessageSid" => "SM123"
      }

      assert {:error, :invalid_payload} = Adapter.parse_webhook(params)
    end

    test "rejects payload missing Body" do
      params = %{
        "From" => "+14155551234",
        "To" => "+14155559999",
        "MessageSid" => "SM123"
      }

      assert {:error, :invalid_payload} = Adapter.parse_webhook(params)
    end

    test "rejects payload missing MessageSid" do
      params = %{
        "From" => "+14155551234",
        "To" => "+14155559999",
        "Body" => "Hello"
      }

      assert {:error, :invalid_payload} = Adapter.parse_webhook(params)
    end

    test "rejects empty map" do
      assert {:error, :invalid_payload} = Adapter.parse_webhook(%{})
    end

    test "rejects payload with nil values" do
      params = %{
        "From" => nil,
        "To" => "+14155559999",
        "Body" => "Hello",
        "MessageSid" => "SM123"
      }

      assert {:error, :invalid_payload} = Adapter.parse_webhook(params)
    end
  end

  describe "send_message/3" do
    test "returns error for invalid phone number format without plus" do
      config = %{
        "account_sid" => "test_sid",
        "auth_token" => "test_token",
        "from_number" => "+15005550006"
      }

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               Adapter.send_message(config, "4155551234", "Hello")
    end

    test "returns error for invalid phone number format with dashes" do
      config = %{
        "account_sid" => "test_sid",
        "auth_token" => "test_token",
        "from_number" => "+15005550006"
      }

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               Adapter.send_message(config, "+1-415-555-1234", "Hello")
    end

    test "returns error for invalid phone number format with spaces" do
      config = %{
        "account_sid" => "test_sid",
        "auth_token" => "test_token",
        "from_number" => "+15005550006"
      }

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               Adapter.send_message(config, "+1 415 555 1234", "Hello")
    end

    test "returns error for invalid phone number format with parentheses" do
      config = %{
        "account_sid" => "test_sid",
        "auth_token" => "test_token",
        "from_number" => "+15005550006"
      }

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               Adapter.send_message(config, "+1(415)5551234", "Hello")
    end

    test "returns error for phone number that is too long" do
      config = %{
        "account_sid" => "test_sid",
        "auth_token" => "test_token",
        "from_number" => "+15005550006"
      }

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               Adapter.send_message(config, "+1234567890123456", "Hello")
    end
  end
end
