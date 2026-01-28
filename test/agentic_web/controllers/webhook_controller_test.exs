defmodule AgenticWeb.WebhookControllerTest do
  use AgenticWeb.ConnCase, async: false

  import Agentic.Factory

  describe "verify/2 - WhatsApp webhook verification" do
    test "returns challenge when verify token is valid", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "whatsapp",
          config: %{"verify_token" => "my-verify-token"}
        )

      conn =
        get(conn, ~p"/api/webhooks/#{integration.webhook_token}", %{
          "hub.mode" => "subscribe",
          "hub.verify_token" => "my-verify-token",
          "hub.challenge" => "challenge_abc123"
        })

      assert text_response(conn, 200) == "challenge_abc123"
    end

    test "returns 403 when verify token is invalid", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "whatsapp",
          config: %{"verify_token" => "my-verify-token"}
        )

      conn =
        get(conn, ~p"/api/webhooks/#{integration.webhook_token}", %{
          "hub.mode" => "subscribe",
          "hub.verify_token" => "wrong-token",
          "hub.challenge" => "challenge_abc123"
        })

      assert json_response(conn, 403)["error"] == "Invalid verification token"
    end

    test "returns 404 when integration token does not exist", %{conn: conn} do
      conn =
        get(conn, ~p"/api/webhooks/nonexistent-token", %{
          "hub.mode" => "subscribe",
          "hub.verify_token" => "any",
          "hub.challenge" => "challenge"
        })

      assert json_response(conn, 404)["error"] == "Integration not found"
    end
  end

  describe "receive/2 - WhatsApp webhook message" do
    test "receives a WhatsApp message and returns 200", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "whatsapp",
          config: %{"verify_token" => "test"}
        )

      payload = %{
        "entry" => [
          %{
            "changes" => [
              %{
                "value" => %{
                  "messages" => [
                    %{
                      "from" => "15551234567",
                      "text" => %{"body" => "Hello"},
                      "type" => "text",
                      "id" => "msg123",
                      "timestamp" => "1234567890"
                    }
                  ],
                  "contacts" => [%{"profile" => %{"name" => "Test User"}}]
                }
              }
            ]
          }
        ]
      }

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/#{integration.webhook_token}", payload)

      assert json_response(conn, 200)["status"] == "received"
    end

    test "receives generic integration type and returns 200", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "generic",
          config: %{}
        )

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/#{integration.webhook_token}", %{"data" => "value"})

      assert json_response(conn, 200)["status"] == "received"
    end
  end

  describe "receive_slack/2 - Slack Events API" do
    test "responds to url_verification challenge", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/slack/events", %{
          "type" => "url_verification",
          "challenge" => "test_challenge_token"
        })

      assert json_response(conn, 200)["challenge"] == "test_challenge_token"
    end

    test "returns ok for unknown event type", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/slack/events", %{"type" => "unknown"})

      assert json_response(conn, 200)["ok"] == true
    end
  end

  describe "trigger_workflow/2" do
    test "returns 404 when trigger token does not exist", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/trigger/nonexistent-token", %{"data" => "test"})

      assert json_response(conn, 404)["error"] == "Trigger not found"
    end

    test "returns 403 when trigger is disabled", %{conn: conn} do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org)

      trigger =
        insert(:trigger,
          workflow: workflow,
          type: "webhook",
          enabled: false
        )

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/trigger/#{trigger.webhook_token}", %{"data" => "test"})

      assert json_response(conn, 403)["error"] == "Trigger is disabled"
    end

    test "queues execution for enabled trigger", %{conn: conn} do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org)

      trigger =
        insert(:trigger,
          workflow: workflow,
          type: "webhook",
          enabled: true
        )

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/trigger/#{trigger.webhook_token}", %{"data" => "test"})

      response = json_response(conn, 202)
      assert response["status"] == "queued"
      assert response["execution_id"] != nil
    end
  end

  describe "receive_sms/2" do
    test "returns 404 as TwiML when integration token does not exist", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> post(~p"/api/webhooks/sms/nonexistent-token", %{
          "From" => "+15551234567",
          "To" => "+15559876543",
          "Body" => "Hello",
          "MessageSid" => "SM123"
        })

      assert conn.status == 404
      assert conn.resp_body =~ "<Response></Response>"
    end

    test "returns TwiML response for valid SMS integration", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration, organization: org, type: "sms", config: %{})

      conn =
        conn
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> post(~p"/api/webhooks/sms/#{integration.webhook_token}", %{
          "From" => "+15551234567",
          "To" => "+15559876543",
          "Body" => "Hello SMS",
          "MessageSid" => "SM456"
        })

      assert conn.resp_body =~ "<Response></Response>"
    end

    test "returns bad request for non-SMS integration type", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration, organization: org, type: "whatsapp", config: %{})

      conn =
        conn
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> post(~p"/api/webhooks/sms/#{integration.webhook_token}", %{
          "From" => "+15551234567",
          "To" => "+15559876543",
          "Body" => "Hello",
          "MessageSid" => "SM789"
        })

      assert conn.status == 400
      assert conn.resp_body =~ "<Response></Response>"
    end
  end

  describe "receive/2 - HTTP integration" do
    test "receives http integration webhook with no secret", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "http",
          config: %{}
        )

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/#{integration.webhook_token}", %{"data" => "test"})

      assert json_response(conn, 200)["status"] == "accepted"
    end

    test "rejects http integration webhook with wrong secret", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "http",
          config: %{"webhook_secret" => "my-secret"}
        )

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-webhook-secret", "wrong-secret")
        |> post(~p"/api/webhooks/#{integration.webhook_token}", %{"data" => "test"})

      assert json_response(conn, 403)["error"] == "Invalid webhook signature"
    end

    test "accepts http integration webhook with correct secret", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "http",
          config: %{"webhook_secret" => "my-secret"}
        )

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-webhook-secret", "my-secret")
        |> post(~p"/api/webhooks/#{integration.webhook_token}", %{"data" => "test"})

      assert json_response(conn, 200)["status"] == "accepted"
    end

    test "rejects http integration webhook when secret required but missing", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "http",
          config: %{"webhook_secret" => "my-secret"}
        )

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/#{integration.webhook_token}", %{"data" => "test"})

      assert json_response(conn, 403)["error"] == "Invalid webhook signature"
    end
  end

  describe "receive/2 - receive not found" do
    test "returns 404 for unknown token on receive", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/nonexistent-token-receive", %{"data" => "test"})

      assert json_response(conn, 404)["error"] == "Integration not found"
    end
  end

  describe "verify/2 - non-whatsapp integration" do
    test "returns ok for non-whatsapp integration verification", %{conn: conn} do
      org = insert(:organization)

      integration =
        insert(:integration,
          organization: org,
          type: "generic",
          config: %{}
        )

      conn =
        get(conn, ~p"/api/webhooks/#{integration.webhook_token}", %{
          "hub.mode" => "subscribe",
          "hub.verify_token" => "any",
          "hub.challenge" => "challenge"
        })

      assert json_response(conn, 200)["status"] == "ok"
    end
  end

  describe "receive_email/2" do
    test "returns OK for email with no matching trigger", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> post(~p"/api/webhooks/email/inbound", %{
          "from" => "sender@example.com",
          "to" => "nobody@inbound.example.com",
          "subject" => "Test Email",
          "text" => "Email body",
          "html" => "<p>Email body</p>",
          "headers" => "",
          "attachments" => "0"
        })

      assert text_response(conn, 200) == "OK"
    end

    test "returns OK for disabled email trigger (not found since query filters enabled only)", %{
      conn: conn
    } do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org)

      _trigger =
        insert(:trigger,
          workflow: workflow,
          type: "email",
          enabled: false,
          config: %{"email_address" => "test@inbound.example.com"}
        )

      conn =
        conn
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> post(~p"/api/webhooks/email/inbound", %{
          "from" => "sender@example.com",
          "to" => "test@inbound.example.com",
          "subject" => "Test Email",
          "text" => "Email body",
          "html" => "",
          "headers" => "",
          "attachments" => "0"
        })

      # Disabled triggers are filtered out by the query, so the result is "not found" -> OK
      assert text_response(conn, 200) == "OK"
    end

    test "triggers execution for enabled email trigger", %{conn: conn} do
      org = insert(:organization)
      workflow = insert(:workflow, organization: org, status: "active")

      _trigger =
        insert(:trigger,
          workflow: workflow,
          type: "email",
          enabled: true,
          config: %{"email_address" => "active@inbound.example.com"}
        )

      conn =
        conn
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> post(~p"/api/webhooks/email/inbound", %{
          "from" => "sender@example.com",
          "to" => "active@inbound.example.com",
          "subject" => "Trigger Test",
          "text" => "Process this",
          "html" => "",
          "headers" => "",
          "attachments" => "0"
        })

      assert text_response(conn, 200) == "OK"
    end
  end

  describe "receive_stripe/2" do
    test "returns 400 when stripe-signature header is missing", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/stripe/#{Ecto.UUID.generate()}", %{
          "type" => "checkout.session.completed"
        })

      assert json_response(conn, 400) == %{"error" => "Missing Stripe-Signature header"}
    end

    test "returns 404 when credential does not exist", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("stripe-signature", "t=123,v1=abc")
        |> post(~p"/api/webhooks/stripe/#{Ecto.UUID.generate()}", %{
          "type" => "checkout.session.completed"
        })

      assert json_response(conn, 404) == %{"error" => "Credential not found"}
    end

    test "returns 400 when webhook secret is not configured", %{conn: conn} do
      org = insert(:organization)

      # Create a Stripe credential without webhook secrets in config
      credential =
        insert(:credential,
          provider: "stripe",
          config: encrypt_stripe_config(%{"api_key" => "sk_test_123"}),
          organization: org
        )

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("stripe-signature", "t=123,v1=abc")
        |> post(~p"/api/webhooks/stripe/#{credential.id}", %{
          "type" => "checkout.session.completed"
        })

      assert json_response(conn, 400) == %{"error" => "No webhook secret configured"}
    end

    test "returns 400 when signature is invalid", %{conn: conn} do
      org = insert(:organization)

      credential =
        insert(:credential,
          provider: "stripe",
          config: encrypt_stripe_config(%{"test_webhook_secret" => "whsec_test_secret"}),
          organization: org
        )

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("stripe-signature", "t=123,v1=invalid_signature")
        |> post(~p"/api/webhooks/stripe/#{credential.id}", %{
          "type" => "checkout.session.completed"
        })

      assert json_response(conn, 400) == %{"error" => "Invalid signature"}
    end
  end

  # Helper to encrypt Stripe credential config using the same method as the factory
  defp encrypt_stripe_config(config) do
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
end
