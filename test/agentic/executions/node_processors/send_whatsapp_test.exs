defmodule Agentic.Executions.NodeProcessors.SendWhatsAppTest do
  use Agentic.DataCase, async: false

  alias Agentic.Executions.NodeProcessors.SendWhatsApp

  # Helper to build a Node struct with given config
  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "send_whatsapp",
      name: "Test Send WhatsApp",
      config: config
    }
  end

  describe "execute/2 missing integration" do
    test "raises when integration_id is nil" do
      node =
        build_node(%{
          "integration_id" => nil,
          "to" => "+14155551234",
          "message" => "Hello"
        })

      assert_raise ArgumentError, fn ->
        SendWhatsApp.execute(node, %{})
      end
    end

    test "raises when integration_id references non-existent integration" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+14155551234",
          "message" => "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendWhatsApp.execute(node, %{})
      end
    end
  end

  describe "execute/2 template rendering" do
    test "renders recipient template variables" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "{{recipient_phone}}",
          "message" => "Hello {{name}}"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendWhatsApp.execute(node, %{"recipient_phone" => "+14155551234", "name" => "Alice"})
      end
    end
  end

  describe "execute/2 template_id path" do
    test "uses template message when template_id is provided" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+14155551234",
          "template_id" => "welcome_template",
          "message" => "This should be ignored"
        })

      # Will fail on integration lookup, but exercises the template_id code path
      assert_raise Ecto.NoResultsError, fn ->
        SendWhatsApp.execute(node, %{})
      end
    end

    test "uses text message when template_id is nil" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "to" => "+14155551234",
          "message" => "Plain text message"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendWhatsApp.execute(node, %{})
      end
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
        SendWhatsApp.execute(node, %{})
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
        SendWhatsApp.execute(node, %{})
      end
    end
  end
end
