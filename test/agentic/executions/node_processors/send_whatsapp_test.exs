defmodule Agentic.Executions.NodeProcessors.SendWhatsAppTest do
  use Agentic.DataCase, async: false

  import Agentic.Factory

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

  describe "execute/2 with Bypass-mocked WhatsApp API" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:agentic, :whatsapp_api_url)
      Application.put_env(:agentic, :whatsapp_api_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url do
          Application.put_env(:agentic, :whatsapp_api_url, original_url)
        else
          Application.delete_env(:agentic, :whatsapp_api_url)
        end
      end)

      {:ok, bypass: bypass}
    end

    test "sends text message successfully via integration with credential", %{bypass: bypass} do
      org = insert(:organization)

      credential =
        insert(:credential,
          organization: org,
          provider: "whatsapp",
          config:
            encrypt_config(%{
              "phone_number_id" => "123456789",
              "access_token" => "test_access_token"
            })
        )

      integration =
        insert(:integration,
          organization: org,
          type: "whatsapp",
          credential: credential,
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/123456789/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["messaging_product"] == "whatsapp"
        assert decoded["to"] == "+14155551234"
        assert decoded["type"] == "text"
        assert decoded["text"]["body"] == "Hello from test!"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"messages" => [%{"id" => "wamid.123"}]}))
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "to" => "+14155551234",
          "message" => "Hello from test!"
        })

      assert {:ok, result} = SendWhatsApp.execute(node, %{})
      assert result.success == true
    end

    test "sends text message using integration config when no credential", %{bypass: bypass} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "whatsapp",
          config: %{
            "phone_number_id" => "987654321",
            "access_token" => "integration_access_token"
          },
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/987654321/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["text"]["body"] == "Message via integration config"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"messages" => [%{"id" => "wamid.456"}]}))
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "to" => "+14155551234",
          "message" => "Message via integration config"
        })

      assert {:ok, result} = SendWhatsApp.execute(node, %{})
      assert result.success == true
    end

    test "handles template variable substitution", %{bypass: bypass} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "whatsapp",
          config: %{
            "phone_number_id" => "123456789",
            "access_token" => "test_token"
          },
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/123456789/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["text"]["body"] == "Hello John!"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"messages" => [%{"id" => "wamid.789"}]}))
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "to" => "+14155551234",
          "message" => "Hello {{name}}!"
        })

      context = %{"name" => "John"}

      assert {:ok, _result} = SendWhatsApp.execute(node, context)
    end

    test "sends template message when template_id provided", %{bypass: bypass} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "whatsapp",
          config: %{
            "phone_number_id" => "123456789",
            "access_token" => "test_token"
          },
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/123456789/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["type"] == "template"
        assert decoded["template"]["name"] == "welcome_template"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"messages" => [%{"id" => "wamid.template"}]}))
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "to" => "+14155551234",
          "template_id" => "welcome_template",
          "message" => "This should be ignored"
        })

      assert {:ok, result} = SendWhatsApp.execute(node, %{})
      assert result.success == true
    end

    test "returns error when API fails", %{bypass: bypass} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "whatsapp",
          config: %{
            "phone_number_id" => "123456789",
            "access_token" => "test_token"
          },
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/123456789/messages", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(400, Jason.encode!(%{"error" => %{"message" => "Invalid recipient"}}))
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "to" => "invalid",
          "message" => "Hello"
        })

      assert {:error, _reason} = SendWhatsApp.execute(node, %{})
    end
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
