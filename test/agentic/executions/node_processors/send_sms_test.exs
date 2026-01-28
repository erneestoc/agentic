defmodule Agentic.Executions.NodeProcessors.SendSMSTest do
  use Agentic.DataCase, async: false

  import Agentic.Factory

  alias Agentic.Executions.NodeProcessors.SendSMS

  # Helper to build a Node struct with given config
  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "send_sms",
      name: "Test Send SMS",
      config: config
    }
  end

  # Helper to encrypt credential config
  defp encrypt_config(config) do
    key = get_encryption_key()
    plaintext = Jason.encode!(config)
    iv = :crypto.strong_rand_bytes(16)
    {ciphertext, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, plaintext, "", true)
    iv <> tag <> ciphertext
  end

  defp get_encryption_key do
    Application.get_env(:agentic, :encryption_key, default_key())
  end

  defp default_key do
    :crypto.hash(:sha256, "agentic_development_key_change_in_production")
  end

  describe "execute/2 E.164 phone validation" do
    test "returns error for invalid phone number format" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "not-a-phone",
          "message" => "Hello"
        })

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{})
    end

    test "returns error for phone number without plus prefix" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "1234567890",
          "message" => "Hello"
        })

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{})
    end

    test "returns error for empty phone number" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "",
          "message" => "Hello"
        })

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{})
    end

    test "returns error for phone with leading zero after plus" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+0123456789",
          "message" => "Hello"
        })

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{})
    end
  end

  describe "execute/2 valid phone number with missing integration" do
    test "raises when integration_id references non-existent integration" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+14155551234",
          "message" => "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSMS.execute(node, %{})
      end
    end

    test "raises when integration_id is nil" do
      node =
        build_node(%{
          "integration_id" => nil,
          "to" => "+14155551234",
          "message" => "Hello"
        })

      assert_raise ArgumentError, fn ->
        SendSMS.execute(node, %{})
      end
    end
  end

  describe "execute/2 template rendering" do
    test "renders phone number template variables" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "{{customer_phone}}",
          "message" => "Hello {{name}}"
        })

      # The rendered phone "+14155551234" is valid E.164, so it passes validation
      # and fails on integration lookup
      assert_raise Ecto.NoResultsError, fn ->
        SendSMS.execute(node, %{"customer_phone" => "+14155551234", "name" => "Alice"})
      end
    end

    test "renders message template variables before validation" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "{{bad_phone}}",
          "message" => "Hello {{name}}"
        })

      # Rendered phone "invalid" fails E.164 validation
      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{"bad_phone" => "invalid", "name" => "Alice"})
    end
  end

  describe "execute/2 config key formats" do
    test "accepts atom keys" do
      node =
        build_node(%{
          integration_id: Ecto.UUID.generate(),
          to: "+14155551234",
          message: "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSMS.execute(node, %{})
      end
    end

    test "accepts string keys" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+14155551234",
          "message" => "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSMS.execute(node, %{})
      end
    end
  end

  describe "execute/2 additional E.164 validation edge cases" do
    test "returns error for phone with letters" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+1415ABC1234",
          "message" => "Hello"
        })

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{})
    end

    test "returns error for phone number too long" do
      # E.164 max is 15 digits
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+12345678901234567890",
          "message" => "Hello"
        })

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{})
    end

    test "returns error for phone with spaces" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+1 415 555 1234",
          "message" => "Hello"
        })

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{})
    end

    test "returns error for phone with dashes" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+1-415-555-1234",
          "message" => "Hello"
        })

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{})
    end

    test "returns error for phone with parentheses" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+1(415)5551234",
          "message" => "Hello"
        })

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, %{})
    end
  end

  describe "execute/2 with integration that has credential" do
    test "passes E.164 validation and proceeds to integration lookup with credential" do
      org = insert(:organization)

      credential =
        insert(:credential,
          organization: org,
          provider: "twilio",
          config:
            encrypt_config(%{
              "account_sid" => "test_sid",
              "auth_token" => "test_token",
              "from_number" => "+15005550006"
            })
        )

      integration =
        insert(:integration,
          organization: org,
          type: "sms",
          credential: credential,
          status: "active"
        )

      # Valid E.164 phone, real integration - should proceed past validation
      # and attempt Twilio API call. Since we can't mock ExTwilio easily,
      # the call will fail at the Twilio API level (not our validation).
      node =
        build_node(%{
          "integration_id" => integration.id,
          "to" => "+14155551234",
          "message" => "Hello from test"
        })

      # The call goes through validation and integration lookup, then fails
      # at ExTwilio which isn't configured with real credentials
      result = SendSMS.execute(node, %{})

      # Either succeeds (unlikely without real creds) or fails at Twilio level
      # The important thing is it doesn't fail on E.164 validation or integration lookup
      assert match?({:error, _}, result) or match?({:ok, _}, result)

      # Verify it's not an E.164 error
      case result do
        {:error, msg} when is_binary(msg) ->
          refute String.contains?(msg, "E.164")

        _ ->
          :ok
      end
    end

    test "passes E.164 validation using integration config directly" do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "sms",
          config: %{
            "account_sid" => "test_sid",
            "auth_token" => "test_token",
            "from_number" => "+15005550006"
          },
          status: "active"
        )

      node =
        build_node(%{
          "integration_id" => integration.id,
          "to" => "+14155551234",
          "message" => "Hello"
        })

      result = SendSMS.execute(node, %{})

      # Verification: didn't fail on E.164 validation
      case result do
        {:error, msg} when is_binary(msg) ->
          refute String.contains?(msg, "E.164")

        _ ->
          :ok
      end
    end
  end

  describe "execute/2 variable substitution with integration" do
    test "substitutes phone variable and validates result" do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "sms",
          config: %{
            "account_sid" => "test_sid",
            "auth_token" => "test_token",
            "from_number" => "+15005550006"
          },
          status: "active"
        )

      # Valid phone via variable
      node =
        build_node(%{
          "integration_id" => integration.id,
          "to" => "{{phone}}",
          "message" => "Hello {{name}}"
        })

      context = %{"phone" => "+14155551234", "name" => "Alice"}
      result = SendSMS.execute(node, context)

      # Should pass E.164 validation
      case result do
        {:error, msg} when is_binary(msg) ->
          refute String.contains?(msg, "E.164")

        _ ->
          :ok
      end
    end

    test "returns E.164 error for invalid phone from variable" do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "sms",
          config: %{
            "account_sid" => "test_sid",
            "auth_token" => "test_token",
            "from_number" => "+15005550006"
          },
          status: "active"
        )

      node =
        build_node(%{
          "integration_id" => integration.id,
          "to" => "{{phone}}",
          "message" => "Hello"
        })

      context = %{"phone" => "555-1234"}

      assert {:error, "Invalid phone number format. Must be E.164 (+1234567890)"} =
               SendSMS.execute(node, context)
    end
  end
end
