defmodule Agentic.Executions.NodeProcessors.SendSMSTest do
  use Agentic.DataCase, async: false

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
end
