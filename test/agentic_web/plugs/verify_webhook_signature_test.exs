defmodule AgenticWeb.Plugs.VerifyWebhookSignatureTest do
  use AgenticWeb.ConnCase, async: true

  alias AgenticWeb.Plugs.VerifyWebhookSignature

  describe "init/1" do
    test "accepts valid provider options" do
      assert %{provider: :slack} = VerifyWebhookSignature.init(provider: :slack)
      assert %{provider: :twilio} = VerifyWebhookSignature.init(provider: :twilio)
      assert %{provider: :sendgrid} = VerifyWebhookSignature.init(provider: :sendgrid)
      assert %{provider: :internal} = VerifyWebhookSignature.init(provider: :internal)
    end

    test "raises on invalid provider" do
      assert_raise ArgumentError, ~r/provider must be one of/, fn ->
        VerifyWebhookSignature.init(provider: :invalid)
      end
    end

    test "raises when provider is missing" do
      assert_raise KeyError, fn ->
        VerifyWebhookSignature.init([])
      end
    end
  end

  describe "call/2 - Slack provider" do
    test "passes through with valid Slack signature", %{conn: conn} do
      signing_secret = "test_slack_signing_secret"
      Application.put_env(:slack, :signing_secret, signing_secret)
      on_exit(fn -> Application.delete_env(:slack, :signing_secret) end)

      timestamp = Integer.to_string(System.system_time(:second))
      raw_body = ~s({"type":"event_callback"})

      base_string = "v0:#{timestamp}:#{raw_body}"

      expected_mac =
        :crypto.mac(:hmac, :sha256, signing_secret, base_string)
        |> Base.encode16(case: :lower)

      signature = "v0=#{expected_mac}"

      conn =
        conn
        |> put_req_header("x-slack-signature", signature)
        |> put_req_header("x-slack-request-timestamp", timestamp)
        |> assign(:raw_body, raw_body)

      opts = VerifyWebhookSignature.init(provider: :slack)
      result = VerifyWebhookSignature.call(conn, opts)

      # Should pass through (not halted)
      refute result.halted
    end

    test "returns 403 with invalid Slack signature", %{conn: conn} do
      Application.put_env(:slack, :signing_secret, "test_secret")
      on_exit(fn -> Application.delete_env(:slack, :signing_secret) end)

      timestamp = Integer.to_string(System.system_time(:second))

      conn =
        conn
        |> put_req_header("x-slack-signature", "v0=invalid_signature")
        |> put_req_header("x-slack-request-timestamp", timestamp)
        |> assign(:raw_body, "some body")

      opts = VerifyWebhookSignature.init(provider: :slack)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end

    test "returns 403 when Slack signature header is missing", %{conn: conn} do
      Application.put_env(:slack, :signing_secret, "test_secret")
      on_exit(fn -> Application.delete_env(:slack, :signing_secret) end)

      conn =
        conn
        |> put_req_header("x-slack-request-timestamp", "12345")
        |> assign(:raw_body, "body")

      opts = VerifyWebhookSignature.init(provider: :slack)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end

    test "returns 403 when Slack timestamp is stale (replay attack)", %{conn: conn} do
      signing_secret = "test_slack_secret"
      Application.put_env(:slack, :signing_secret, signing_secret)
      on_exit(fn -> Application.delete_env(:slack, :signing_secret) end)

      # Timestamp from 10 minutes ago (> 5 minute threshold)
      stale_timestamp = Integer.to_string(System.system_time(:second) - 600)
      raw_body = "test"
      base_string = "v0:#{stale_timestamp}:#{raw_body}"

      mac =
        :crypto.mac(:hmac, :sha256, signing_secret, base_string)
        |> Base.encode16(case: :lower)

      conn =
        conn
        |> put_req_header("x-slack-signature", "v0=#{mac}")
        |> put_req_header("x-slack-request-timestamp", stale_timestamp)
        |> assign(:raw_body, raw_body)

      opts = VerifyWebhookSignature.init(provider: :slack)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end
  end

  describe "call/2 - Internal provider" do
    test "passes through with valid internal secret", %{conn: conn} do
      Application.put_env(:agentic, :webhook_secret, "my-secret-key")
      on_exit(fn -> Application.delete_env(:agentic, :webhook_secret) end)

      conn =
        conn
        |> put_req_header("x-webhook-secret", "my-secret-key")

      opts = VerifyWebhookSignature.init(provider: :internal)
      result = VerifyWebhookSignature.call(conn, opts)

      refute result.halted
    end

    test "returns 403 with wrong internal secret", %{conn: conn} do
      Application.put_env(:agentic, :webhook_secret, "correct-secret")
      on_exit(fn -> Application.delete_env(:agentic, :webhook_secret) end)

      conn =
        conn
        |> put_req_header("x-webhook-secret", "wrong-secret")

      opts = VerifyWebhookSignature.init(provider: :internal)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end

    test "returns 403 when internal secret header is missing", %{conn: conn} do
      Application.put_env(:agentic, :webhook_secret, "some-secret")
      on_exit(fn -> Application.delete_env(:agentic, :webhook_secret) end)

      opts = VerifyWebhookSignature.init(provider: :internal)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end
  end

  describe "call/2 - SendGrid provider" do
    test "passes through when no token configured (development mode)", %{conn: conn} do
      Application.delete_env(:agentic, :sendgrid_webhook_token)

      opts = VerifyWebhookSignature.init(provider: :sendgrid)
      result = VerifyWebhookSignature.call(conn, opts)

      refute result.halted
    end

    test "passes through when token is empty string", %{conn: conn} do
      Application.put_env(:agentic, :sendgrid_webhook_token, "")
      on_exit(fn -> Application.delete_env(:agentic, :sendgrid_webhook_token) end)

      opts = VerifyWebhookSignature.init(provider: :sendgrid)
      result = VerifyWebhookSignature.call(conn, opts)

      refute result.halted
    end

    test "returns 403 with wrong SendGrid token", %{conn: conn} do
      Application.put_env(:agentic, :sendgrid_webhook_token, "correct-token")
      on_exit(fn -> Application.delete_env(:agentic, :sendgrid_webhook_token) end)

      conn = %{conn | query_params: %{"token" => "wrong-token"}}

      opts = VerifyWebhookSignature.init(provider: :sendgrid)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end
  end

  describe "call/2 - Twilio provider" do
    test "returns 403 when twilio signature header is missing", %{conn: conn} do
      opts = VerifyWebhookSignature.init(provider: :twilio)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end

    test "returns 403 when twilio auth token is not configured", %{conn: conn} do
      Application.delete_env(:ex_twilio, :auth_token)

      conn =
        conn
        |> put_req_header("x-twilio-signature", "some_signature")

      opts = VerifyWebhookSignature.init(provider: :twilio)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end

    test "passes through with valid Twilio signature", %{conn: conn} do
      auth_token = "test_twilio_auth_token"
      Application.put_env(:ex_twilio, :auth_token, auth_token)
      on_exit(fn -> Application.delete_env(:ex_twilio, :auth_token) end)

      # Build a connection with known properties
      conn =
        conn
        |> Map.put(:scheme, :https)
        |> Map.put(:host, "example.com")
        |> Map.put(:port, 443)
        |> Map.put(:request_path, "/api/webhooks/sms/token123")
        |> Map.put(:body_params, %{"Body" => "Hello", "From" => "+1234"})

      url = "https://example.com/api/webhooks/sms/token123"
      params = %{"Body" => "Hello", "From" => "+1234"}

      data =
        params
        |> Enum.sort_by(fn {key, _} -> key end)
        |> Enum.reduce(url, fn {key, value}, acc -> acc <> key <> to_string(value) end)

      expected =
        :crypto.mac(:hmac, :sha, auth_token, data)
        |> Base.encode64()

      conn = put_req_header(conn, "x-twilio-signature", expected)

      opts = VerifyWebhookSignature.init(provider: :twilio)
      result = VerifyWebhookSignature.call(conn, opts)

      refute result.halted
    end

    test "returns 403 with wrong Twilio signature", %{conn: conn} do
      auth_token = "test_twilio_auth_token"
      Application.put_env(:ex_twilio, :auth_token, auth_token)
      on_exit(fn -> Application.delete_env(:ex_twilio, :auth_token) end)

      conn =
        conn
        |> Map.put(:scheme, :https)
        |> Map.put(:host, "example.com")
        |> Map.put(:port, 443)
        |> Map.put(:request_path, "/api/webhooks/sms/token123")
        |> Map.put(:body_params, %{})
        |> put_req_header("x-twilio-signature", "wrong_signature")

      opts = VerifyWebhookSignature.init(provider: :twilio)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end
  end

  describe "call/2 - SendGrid with valid token" do
    test "passes through with valid query param token", %{conn: conn} do
      Application.put_env(:agentic, :sendgrid_webhook_token, "valid-token")
      on_exit(fn -> Application.delete_env(:agentic, :sendgrid_webhook_token) end)

      conn = %{conn | query_params: %{"token" => "valid-token"}}

      opts = VerifyWebhookSignature.init(provider: :sendgrid)
      result = VerifyWebhookSignature.call(conn, opts)

      refute result.halted
    end

    test "passes through with valid header token", %{conn: conn} do
      Application.put_env(:agentic, :sendgrid_webhook_token, "header-token")
      on_exit(fn -> Application.delete_env(:agentic, :sendgrid_webhook_token) end)

      conn =
        conn
        |> put_req_header("x-sendgrid-token", "header-token")
        |> Map.put(:query_params, %{})

      opts = VerifyWebhookSignature.init(provider: :sendgrid)
      result = VerifyWebhookSignature.call(conn, opts)

      refute result.halted
    end

    test "returns 403 when no token provided but expected", %{conn: conn} do
      Application.put_env(:agentic, :sendgrid_webhook_token, "expected-token")
      on_exit(fn -> Application.delete_env(:agentic, :sendgrid_webhook_token) end)

      conn = %{conn | query_params: %{}}

      opts = VerifyWebhookSignature.init(provider: :sendgrid)
      result = VerifyWebhookSignature.call(conn, opts)

      assert result.halted
      assert result.status == 403
    end
  end

  describe "verify_signature/2 - Slack raw body handling" do
    test "returns error when raw body is nil", %{conn: conn} do
      Application.put_env(:slack, :signing_secret, "test_secret")
      on_exit(fn -> Application.delete_env(:slack, :signing_secret) end)

      timestamp = Integer.to_string(System.system_time(:second))

      conn =
        conn
        |> put_req_header("x-slack-signature", "v0=something")
        |> put_req_header("x-slack-request-timestamp", timestamp)

      # raw_body not set in assigns
      result = VerifyWebhookSignature.verify_signature(conn, :slack)
      assert result == :error
    end
  end

  describe "verify_signature/2 - Internal without config" do
    test "returns error when no webhook_secret configured", %{conn: conn} do
      Application.delete_env(:agentic, :webhook_secret)

      conn = put_req_header(conn, "x-webhook-secret", "any-secret")

      result = VerifyWebhookSignature.verify_signature(conn, :internal)
      assert result == :error
    end
  end
end
