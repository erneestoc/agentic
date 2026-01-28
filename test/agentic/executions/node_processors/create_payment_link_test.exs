defmodule Agentic.Executions.NodeProcessors.CreatePaymentLinkTest do
  # async: false because Bypass tests modify global :stripity_stripe config
  use Agentic.DataCase, async: false

  alias Agentic.Executions.NodeProcessors.CreatePaymentLink

  # Helper to build a Node struct with given config
  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "create_payment_link",
      name: "Test Payment Link",
      config: config
    }
  end

  # Helper to encrypt credential config the same way the application does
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

  defp insert_stripe_credential(org, stripe_config) do
    {:ok, credential} =
      Agentic.Repo.insert(%Agentic.Credentials.Credential{
        id: Ecto.UUID.generate(),
        name: "Test Stripe",
        provider: "stripe",
        config: encrypt_config(stripe_config),
        organization_id: org.id
      })

    credential
  end

  describe "execute/2 missing credential_id" do
    test "returns error when credential_id is not provided" do
      node = build_node(%{"line_items" => "[]"})

      assert {:error, "Create Payment Link requires a credential_id"} =
               CreatePaymentLink.execute(node, %{})
    end

    test "returns error when credential_id is nil" do
      node = build_node(%{"credential_id" => nil, "line_items" => "[]"})

      assert {:error, "Create Payment Link requires a credential_id"} =
               CreatePaymentLink.execute(node, %{})
    end
  end

  describe "execute/2 credential not found" do
    test "returns error when credential does not exist in DB" do
      fake_id = Ecto.UUID.generate()
      node = build_node(%{"credential_id" => fake_id, "line_items" => "[]"})

      assert {:error, "Stripe credential not found: " <> ^fake_id} =
               CreatePaymentLink.execute(node, %{})
    end
  end

  describe "execute/2 credential key errors" do
    test "returns error when credential has no test key for test mode" do
      org = insert(:organization)
      credential = insert_stripe_credential(org, %{"live_secret_key" => "sk_live_abc"})

      node =
        build_node(%{
          "credential_id" => credential.id,
          "line_items" =>
            Jason.encode!([%{"name" => "Widget", "price" => 10.00, "quantity" => 1}])
        })

      assert {:error, "no test secret key configured"} =
               CreatePaymentLink.execute(node, %{})
    end

    test "returns error when credential has no live key for live mode" do
      org = insert(:organization)
      credential = insert_stripe_credential(org, %{"test_secret_key" => "sk_test_abc"})

      node =
        build_node(%{
          "credential_id" => credential.id,
          "line_items" =>
            Jason.encode!([%{"name" => "Widget", "price" => 10.00, "quantity" => 1}])
        })

      assert {:error, "no live secret key configured"} =
               CreatePaymentLink.execute(node, %{"__stripe_mode__" => "live"})
    end
  end

  describe "execute/2 template resolution" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:stripity_stripe, :api_base_url)
      Application.put_env(:stripity_stripe, :api_base_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url,
          do: Application.put_env(:stripity_stripe, :api_base_url, original_url),
          else: Application.delete_env(:stripity_stripe, :api_base_url)
      end)

      org = insert(:organization)

      credential =
        insert_stripe_credential(org, %{"test_secret_key" => "sk_test_bypass_key_123"})

      %{bypass: bypass, credential: credential}
    end

    test "resolves {{variable}} in line item names from context", %{
      bypass: bypass,
      credential: credential
    } do
      Bypass.expect_once(bypass, "POST", "/v1/payment_links", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "id" => "plink_tmpl_test",
            "object" => "payment_link",
            "url" => "https://buy.stripe.com/test_tmpl",
            "active" => true,
            "livemode" => false
          })
        )
      end)

      line_items =
        Jason.encode!([
          %{"name" => "{{product_name}}", "price" => "{{product_price}}", "quantity" => 1}
        ])

      node = build_node(%{"credential_id" => credential.id, "line_items" => line_items})

      context = %{
        "product_name" => "Custom Widget",
        "product_price" => "29.99"
      }

      assert {:ok, result} = CreatePaymentLink.execute(node, context)
      assert result.url == "https://buy.stripe.com/test_tmpl"
      assert result.payment_link_id == "plink_tmpl_test"
      assert result.mode == "test"
    end

    test "resolves nested context variables with dot notation", %{
      bypass: bypass,
      credential: credential
    } do
      Bypass.expect_once(bypass, "POST", "/v1/payment_links", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "id" => "plink_nested_test",
            "object" => "payment_link",
            "url" => "https://buy.stripe.com/test_nested",
            "active" => true,
            "livemode" => false
          })
        )
      end)

      line_items =
        Jason.encode!([
          %{"name" => "{{order.item_name}}", "price" => "15.00", "quantity" => 1}
        ])

      node = build_node(%{"credential_id" => credential.id, "line_items" => line_items})

      context = %{
        "order" => %{"item_name" => "Nested Widget"}
      }

      assert {:ok, result} = CreatePaymentLink.execute(node, context)
      assert result.url == "https://buy.stripe.com/test_nested"
    end

    test "unresolved variables render as empty string", %{
      bypass: bypass,
      credential: credential
    } do
      Bypass.expect_once(bypass, "POST", "/v1/payment_links", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "id" => "plink_unresolved",
            "object" => "payment_link",
            "url" => "https://buy.stripe.com/test_unresolved",
            "active" => true,
            "livemode" => false
          })
        )
      end)

      line_items =
        Jason.encode!([
          %{"name" => "{{missing_var}}", "price" => "10.00", "quantity" => 1}
        ])

      node = build_node(%{"credential_id" => credential.id, "line_items" => line_items})

      # Empty context means {{missing_var}} won't resolve -- it becomes empty string ""
      assert {:ok, _result} = CreatePaymentLink.execute(node, %{})
    end

    test "uses __stripe_mode__ from context to select mode", %{
      bypass: bypass,
      credential: credential
    } do
      # Re-create credential with live key since we're testing live mode
      org_id = credential.organization_id

      {:ok, live_credential} =
        Agentic.Repo.insert(%Agentic.Credentials.Credential{
          id: Ecto.UUID.generate(),
          name: "Live Stripe",
          provider: "stripe",
          config: encrypt_config(%{"live_secret_key" => "sk_live_bypass_key_123"}),
          organization_id: org_id
        })

      Bypass.expect_once(bypass, "POST", "/v1/payment_links", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "id" => "plink_live_test",
            "object" => "payment_link",
            "url" => "https://buy.stripe.com/live_test",
            "active" => true,
            "livemode" => true
          })
        )
      end)

      line_items =
        Jason.encode!([
          %{"name" => "Live Widget", "price" => "50.00", "quantity" => 1}
        ])

      node =
        build_node(%{"credential_id" => live_credential.id, "line_items" => line_items})

      context = %{"__stripe_mode__" => "live"}

      assert {:ok, result} = CreatePaymentLink.execute(node, context)
      assert result.mode == "live"
    end
  end

  describe "execute/2 line items parsing" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:stripity_stripe, :api_base_url)
      Application.put_env(:stripity_stripe, :api_base_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url,
          do: Application.put_env(:stripity_stripe, :api_base_url, original_url),
          else: Application.delete_env(:stripity_stripe, :api_base_url)
      end)

      org = insert(:organization)

      credential =
        insert_stripe_credential(org, %{"test_secret_key" => "sk_test_bypass_key_123"})

      %{bypass: bypass, credential: credential}
    end

    test "parses line_items from JSON string", %{bypass: bypass, credential: credential} do
      Bypass.expect_once(bypass, "POST", "/v1/payment_links", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "id" => "plink_json_str",
            "object" => "payment_link",
            "url" => "https://buy.stripe.com/test_json",
            "active" => true,
            "livemode" => false
          })
        )
      end)

      json_items =
        Jason.encode!([
          %{"name" => "Widget", "price" => 10.00, "quantity" => 2}
        ])

      node = build_node(%{"credential_id" => credential.id, "line_items" => json_items})

      assert {:ok, result} = CreatePaymentLink.execute(node, %{})
      assert result.payment_link_id == "plink_json_str"
    end

    test "accepts line_items as a list directly", %{bypass: bypass, credential: credential} do
      Bypass.expect_once(bypass, "POST", "/v1/payment_links", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "id" => "plink_list",
            "object" => "payment_link",
            "url" => "https://buy.stripe.com/test_list",
            "active" => true,
            "livemode" => false
          })
        )
      end)

      list_items = [%{"name" => "Gadget", "price" => 25.50, "quantity" => 1}]

      node = build_node(%{"credential_id" => credential.id, "line_items" => list_items})

      assert {:ok, result} = CreatePaymentLink.execute(node, %{})
      assert result.payment_link_id == "plink_list"
    end

    test "defaults to empty list when line_items is invalid JSON", %{
      bypass: bypass,
      credential: credential
    } do
      Bypass.expect_once(bypass, "POST", "/v1/payment_links", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "id" => "plink_empty",
            "object" => "payment_link",
            "url" => "https://buy.stripe.com/test_empty",
            "active" => true,
            "livemode" => false
          })
        )
      end)

      node =
        build_node(%{"credential_id" => credential.id, "line_items" => "not valid json {{"})

      assert {:ok, _result} = CreatePaymentLink.execute(node, %{})
    end
  end

  describe "execute/2 Stripe API error handling" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:stripity_stripe, :api_base_url)
      Application.put_env(:stripity_stripe, :api_base_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url,
          do: Application.put_env(:stripity_stripe, :api_base_url, original_url),
          else: Application.delete_env(:stripity_stripe, :api_base_url)
      end)

      org = insert(:organization)

      credential =
        insert_stripe_credential(org, %{"test_secret_key" => "sk_test_bypass_key_123"})

      %{bypass: bypass, credential: credential}
    end

    test "returns error when Stripe API returns an error", %{
      bypass: bypass,
      credential: credential
    } do
      Bypass.expect_once(bypass, "POST", "/v1/payment_links", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          400,
          Jason.encode!(%{
            "error" => %{
              "type" => "invalid_request_error",
              "message" => "You must provide at least one line item"
            }
          })
        )
      end)

      node =
        build_node(%{
          "credential_id" => credential.id,
          "line_items" => "[]"
        })

      assert {:error, message} = CreatePaymentLink.execute(node, %{})
      assert message =~ "line item"
    end
  end

  describe "execute/2 metadata template resolution" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:stripity_stripe, :api_base_url)
      Application.put_env(:stripity_stripe, :api_base_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url,
          do: Application.put_env(:stripity_stripe, :api_base_url, original_url),
          else: Application.delete_env(:stripity_stripe, :api_base_url)
      end)

      org = insert(:organization)

      credential =
        insert_stripe_credential(org, %{"test_secret_key" => "sk_test_bypass_key_123"})

      %{bypass: bypass, credential: credential}
    end

    test "resolves templates in metadata values", %{bypass: bypass, credential: credential} do
      Bypass.expect_once(bypass, "POST", "/v1/payment_links", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{
            "id" => "plink_meta",
            "object" => "payment_link",
            "url" => "https://buy.stripe.com/test_meta",
            "active" => true,
            "livemode" => false
          })
        )
      end)

      node =
        build_node(%{
          "credential_id" => credential.id,
          "line_items" =>
            Jason.encode!([%{"name" => "Widget", "price" => "10.00", "quantity" => 1}]),
          "metadata" => %{"order_ref" => "{{ref_id}}", "source" => "workflow"}
        })

      context = %{"ref_id" => "ORD-12345"}

      assert {:ok, result} = CreatePaymentLink.execute(node, context)
      assert result.payment_link_id == "plink_meta"
    end
  end
end
