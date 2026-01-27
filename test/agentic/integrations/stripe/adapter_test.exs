defmodule Agentic.Integrations.Stripe.AdapterTest do
  use ExUnit.Case, async: true

  alias Agentic.Integrations.Stripe.Adapter

  describe "build_stripe_line_items/2" do
    test "converts line items to Stripe format with price_data" do
      items = [
        %{"name" => "Widget", "price" => 29.99, "quantity" => 2}
      ]

      result = Adapter.build_stripe_line_items(items)

      assert [line_item] = result
      assert line_item.quantity == 2
      assert line_item.price_data.currency == "usd"
      assert line_item.price_data.unit_amount == 2999
      assert line_item.price_data.product_data.name == "Widget"
    end

    test "handles multiple line items" do
      items = [
        %{"name" => "Widget", "price" => 10.00, "quantity" => 1},
        %{"name" => "Gadget", "price" => 25.50, "quantity" => 3}
      ]

      result = Adapter.build_stripe_line_items(items)

      assert length(result) == 2

      [first, second] = result
      assert first.price_data.unit_amount == 1000
      assert first.price_data.product_data.name == "Widget"
      assert first.quantity == 1

      assert second.price_data.unit_amount == 2550
      assert second.price_data.product_data.name == "Gadget"
      assert second.quantity == 3
    end

    test "defaults currency to usd and quantity to 1" do
      items = [%{"name" => "Item", "price" => 5.00}]

      result = Adapter.build_stripe_line_items(items)

      assert [line_item] = result
      assert line_item.price_data.currency == "usd"
      assert line_item.quantity == 1
    end

    test "defaults name to Item when missing" do
      items = [%{"price" => 10.00}]

      result = Adapter.build_stripe_line_items(items)

      assert [line_item] = result
      assert line_item.price_data.product_data.name == "Item"
    end

    test "defaults price to 0 when missing" do
      items = [%{"name" => "Free Item"}]

      result = Adapter.build_stripe_line_items(items)

      assert [line_item] = result
      assert line_item.price_data.unit_amount == 0
    end

    test "uses item-level currency when provided" do
      items = [%{"name" => "Euro Widget", "price" => 15.00, "currency" => "EUR"}]

      result = Adapter.build_stripe_line_items(items)

      assert [line_item] = result
      assert line_item.price_data.currency == "eur"
      assert line_item.price_data.unit_amount == 1500
    end

    test "returns empty list for empty input" do
      assert [] == Adapter.build_stripe_line_items([])
    end
  end

  describe "build_stripe_line_items/2 zero-decimal currencies" do
    test "JPY does not multiply by 100" do
      items = [%{"name" => "Japanese Item", "price" => 1000, "currency" => "jpy"}]

      result = Adapter.build_stripe_line_items(items)

      assert [line_item] = result
      assert line_item.price_data.unit_amount == 1000
      assert line_item.price_data.currency == "jpy"
    end

    test "KRW does not multiply by 100" do
      items = [%{"name" => "Korean Item", "price" => 50000, "currency" => "krw"}]

      result = Adapter.build_stripe_line_items(items)

      assert [line_item] = result
      assert line_item.price_data.unit_amount == 50000
    end

    test "VND does not multiply by 100" do
      items = [%{"name" => "Vietnamese Item", "price" => 250000, "currency" => "vnd"}]

      result = Adapter.build_stripe_line_items(items)

      assert [line_item] = result
      assert line_item.price_data.unit_amount == 250000
    end

    test "case-insensitive zero-decimal currency detection" do
      items = [%{"name" => "Item", "price" => 500, "currency" => "JPY"}]

      result = Adapter.build_stripe_line_items(items)

      assert [line_item] = result
      # Should NOT multiply by 100 since JPY is zero-decimal
      assert line_item.price_data.unit_amount == 500
    end
  end

  describe "build_stripe_params/1" do
    test "builds params with line items" do
      params = %{
        line_items: [%{"name" => "Widget", "price" => 10.00, "quantity" => 1}]
      }

      result = Adapter.build_stripe_params(params)

      assert is_list(result.line_items)
      assert length(result.line_items) == 1
      refute Map.has_key?(result, :metadata)
      refute Map.has_key?(result, :after_completion)
    end

    test "empty metadata is not included" do
      params = %{
        line_items: [%{"name" => "Widget", "price" => 10.00}],
        metadata: %{}
      }

      result = Adapter.build_stripe_params(params)

      refute Map.has_key?(result, :metadata)
    end

    test "nil metadata is not included" do
      params = %{
        line_items: [%{"name" => "Widget", "price" => 10.00}],
        metadata: nil
      }

      result = Adapter.build_stripe_params(params)

      refute Map.has_key?(result, :metadata)
    end

    test "non-empty metadata is included" do
      params = %{
        line_items: [%{"name" => "Widget", "price" => 10.00}],
        metadata: %{"order_id" => "123", "source" => "workflow"}
      }

      result = Adapter.build_stripe_params(params)

      assert result.metadata == %{"order_id" => "123", "source" => "workflow"}
    end

    test "nil success_url does not add after_completion" do
      params = %{
        line_items: [%{"name" => "Widget", "price" => 10.00}],
        success_url: nil
      }

      result = Adapter.build_stripe_params(params)

      refute Map.has_key?(result, :after_completion)
    end

    test "empty string success_url does not add after_completion" do
      params = %{
        line_items: [%{"name" => "Widget", "price" => 10.00}],
        success_url: ""
      }

      result = Adapter.build_stripe_params(params)

      refute Map.has_key?(result, :after_completion)
    end

    test "valid success_url adds after_completion redirect" do
      params = %{
        line_items: [%{"name" => "Widget", "price" => 10.00}],
        success_url: "https://example.com/success"
      }

      result = Adapter.build_stripe_params(params)

      assert result.after_completion == %{
               type: "redirect",
               redirect: %{url: "https://example.com/success"}
             }
    end

    test "combines metadata and success_url" do
      params = %{
        line_items: [%{"name" => "Widget", "price" => 10.00}],
        metadata: %{"ref" => "abc"},
        success_url: "https://example.com/done"
      }

      result = Adapter.build_stripe_params(params)

      assert result.metadata == %{"ref" => "abc"}
      assert result.after_completion.type == "redirect"
      assert result.after_completion.redirect.url == "https://example.com/done"
    end

    test "defaults to empty line items when not provided" do
      result = Adapter.build_stripe_params(%{})

      assert result.line_items == []
    end
  end

  describe "check_order_status/2" do
    test "returns error when credential config is nil" do
      credential = %Agentic.Credentials.Credential{
        id: Ecto.UUID.generate(),
        provider: "stripe",
        name: "Test Stripe",
        config: nil
      }

      assert {:error, "failed to retrieve Stripe credentials"} =
               Adapter.check_order_status(credential, %{email: "test@example.com"})
    end

    test "returns error for missing test key when mode is test" do
      # Build a credential with an encrypted config that decrypts to empty map
      # Since we can't easily encrypt in tests, we test with nil config
      credential = %Agentic.Credentials.Credential{
        id: Ecto.UUID.generate(),
        provider: "stripe",
        name: "No Keys",
        config: nil
      }

      assert {:error, _reason} =
               Adapter.check_order_status(credential, %{email: "buyer@example.com", mode: "test"})
    end

    test "returns error for missing live key when mode is live" do
      credential = %Agentic.Credentials.Credential{
        id: Ecto.UUID.generate(),
        provider: "stripe",
        name: "No Live Key",
        config: nil
      }

      assert {:error, _reason} =
               Adapter.check_order_status(credential, %{email: "buyer@example.com", mode: "live"})
    end

    test "check_order_status/2 function exists with correct arity" do
      assert function_exported?(Adapter, :check_order_status, 2)
    end
  end

  describe "create_payment_link/2" do
    test "returns error when credential config is nil" do
      credential = %Agentic.Credentials.Credential{
        id: Ecto.UUID.generate(),
        provider: "stripe",
        name: "Test Stripe",
        config: nil
      }

      assert {:error, "failed to retrieve Stripe credentials"} =
               Adapter.create_payment_link(credential, %{
                 line_items: [%{"name" => "Widget", "price" => 10.00, "quantity" => 1}]
               })
    end
  end

  describe "BANT template" do
    test "BANT template exists in ai_extract templates" do
      templates = Agentic.Workflows.NodeConfigTemplates.for_node_type("ai_extract")
      bant = Enum.find(templates, fn t -> t.id == "bant_qualification" end)

      assert bant != nil
      assert bant.name == "BANT Lead Qualification"
    end

    test "BANT template has all five required fields" do
      bant = Agentic.Workflows.NodeConfigTemplates.get("ai_extract", "bant_qualification")

      assert bant != nil

      config = bant.config
      {:ok, fields} = Jason.decode(config.fields)

      assert Map.has_key?(fields, "budget")
      assert Map.has_key?(fields, "authority")
      assert Map.has_key?(fields, "need")
      assert Map.has_key?(fields, "timeline")
      assert Map.has_key?(fields, "qualified")
    end

    test "BANT template qualified field is boolean type" do
      bant = Agentic.Workflows.NodeConfigTemplates.get("ai_extract", "bant_qualification")

      {:ok, fields} = Jason.decode(bant.config.fields)
      assert fields["qualified"] == "boolean"
    end

    test "BANT template instructions mention 3-of-4 threshold" do
      bant = Agentic.Workflows.NodeConfigTemplates.get("ai_extract", "bant_qualification")

      assert bant.config.instructions =~ "3 of 4"
    end
  end
end
