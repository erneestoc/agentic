defmodule AgenticWeb.WebhookControllerTest do
  use AgenticWeb.ConnCase, async: true

  import Agentic.Factory

  describe "receive_stripe/2" do
    test "returns 400 when stripe-signature header is missing", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/stripe/#{Ecto.UUID.generate()}", %{"type" => "checkout.session.completed"})

      assert json_response(conn, 400) == %{"error" => "Missing Stripe-Signature header"}
    end

    test "returns 404 when credential does not exist", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("stripe-signature", "t=123,v1=abc")
        |> post(~p"/api/webhooks/stripe/#{Ecto.UUID.generate()}", %{"type" => "checkout.session.completed"})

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
        |> post(~p"/api/webhooks/stripe/#{credential.id}", %{"type" => "checkout.session.completed"})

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
        |> post(~p"/api/webhooks/stripe/#{credential.id}", %{"type" => "checkout.session.completed"})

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
