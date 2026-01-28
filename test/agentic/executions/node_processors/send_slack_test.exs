defmodule Agentic.Executions.NodeProcessors.SendSlackTest do
  use Agentic.DataCase, async: false

  import Agentic.Factory

  alias Agentic.Executions.NodeProcessors.SendSlack

  # Helper to build a Node struct with given config
  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "send_slack",
      name: "Test Send Slack",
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

  describe "execute/2 with Bypass-mocked Slack API" do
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

      {:ok, bypass: bypass}
    end

    test "sends message to channel successfully via integration with credential", %{bypass: bypass} do
      org = insert(:organization)

      credential =
        insert(:credential,
          organization: org,
          provider: "slack",
          config: encrypt_config(%{"bot_token" => "xoxb-test-token"})
        )

      integration =
        insert(:integration,
          organization: org,
          type: "slack",
          credential: credential,
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["channel"] == "#general"
        assert decoded["text"] == "Hello from workflow!"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "ok" => true,
            "ts" => "1234567890.123456",
            "channel" => "C12345"
          })
        )
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "channel" => "#general",
          "message" => "Hello from workflow!"
        })

      assert {:ok, result} = SendSlack.execute(node, %{})
      assert result.success == true
      assert result.ts == "1234567890.123456"
      assert result.channel == "C12345"
    end

    test "sends message using integration config when no credential", %{bypass: bypass} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "slack",
          config: %{"bot_token" => "xoxb-integration-token"},
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["text"] == "Message via integration"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"ok" => true, "ts" => "123", "channel" => "C999"}))
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "channel" => "#alerts",
          "message" => "Message via integration"
        })

      assert {:ok, _result} = SendSlack.execute(node, %{})
    end

    test "handles variable substitution in message", %{bypass: bypass} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "slack",
          config: %{"bot_token" => "xoxb-test"},
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["text"] == "User John signed up!"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"ok" => true, "ts" => "123", "channel" => "C1"}))
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "channel" => "#signups",
          "message" => "User {{user_name}} signed up!"
        })

      context = %{"user_name" => "John"}

      assert {:ok, _result} = SendSlack.execute(node, context)
    end

    test "handles channel from variable", %{bypass: bypass} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "slack",
          config: %{"bot_token" => "xoxb-test"},
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["channel"] == "#alerts"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"ok" => true, "ts" => "123", "channel" => "C2"}))
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "channel" => "{{target_channel}}",
          "message" => "Alert!"
        })

      context = %{"target_channel" => "#alerts"}

      assert {:ok, _result} = SendSlack.execute(node, context)
    end

    test "returns error when Slack API returns error response", %{bypass: bypass} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "slack",
          config: %{"bot_token" => "xoxb-test"},
          status: "active"
        )

      Bypass.expect_once(bypass, "POST", "/chat.postMessage", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "ok" => false,
            "error" => "channel_not_found"
          })
        )
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "channel" => "#nonexistent",
          "message" => "Hello"
        })

      assert {:error, {:slack_error, "channel_not_found"}} = SendSlack.execute(node, %{})
    end

    test "returns error when API returns HTTP error", %{bypass: bypass} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "slack",
          config: %{"bot_token" => "xoxb-test"},
          status: "active"
        )

      Bypass.expect(bypass, "POST", "/chat.postMessage", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(500, Jason.encode!(%{"error" => "server_error"}))
      end)

      node =
        build_node(%{
          "integration_id" => integration.id,
          "channel" => "#general",
          "message" => "Hello"
        })

      assert {:error, {:api_error, 500, _}} = SendSlack.execute(node, %{})
    end
  end

  describe "execute/2 missing integration_id" do
    test "raises when integration_id is nil" do
      node =
        build_node(%{
          "integration_id" => nil,
          "channel" => "#general",
          "message" => "Hello"
        })

      assert_raise ArgumentError, fn ->
        SendSlack.execute(node, %{})
      end
    end

    test "raises when integration_id references non-existent integration" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "channel" => "#general",
          "message" => "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{})
      end
    end
  end

  describe "execute/2 template rendering" do
    test "renders channel template variables" do
      # We test the template rendering indirectly by confirming it doesn't crash
      # on template syntax. The actual send will fail due to missing integration.
      channel = "#" <> "{{team_channel}}"
      message = "Hello " <> "{{name}}"

      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "channel" => channel,
          "message" => message
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{"team_channel" => "engineering", "name" => "Alice"})
      end
    end
  end

  describe "execute/2 config key formats" do
    test "accepts atom keys for integration_id" do
      node =
        build_node(%{
          integration_id: Ecto.UUID.generate(),
          channel: "#general",
          message: "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{})
      end
    end

    test "accepts string keys for integration_id" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "channel" => "#general",
          "message" => "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{})
      end
    end
  end

  describe "execute/2 optional config" do
    test "handles nil blocks and thread_ts without error" do
      # Both blocks and thread_ts are optional. Should not error on nil values.
      # Will still fail due to missing integration.
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "channel" => "#general",
          "message" => "Hello",
          "blocks" => nil,
          "thread_ts" => nil
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{})
      end
    end
  end
end
