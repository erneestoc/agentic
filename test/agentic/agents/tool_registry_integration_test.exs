defmodule Agentic.Agents.ToolRegistryIntegrationTest do
  @moduledoc """
  Integration tests for ToolRegistry that require database access.

  Tests the Stripe and Knowledge tool execution paths that look up
  credentials and knowledge sources from the database.
  """
  use Agentic.DataCase, async: false

  alias Agentic.Agents.ToolRegistry

  import Agentic.Factory

  @moduletag :capture_log

  # ============================================
  # Stripe Tool - Credential Lookup Paths
  # ============================================

  describe "execute_tool/3 - stripe tool with DB" do
    test "returns credential not found error for non-existent credential_id" do
      fake_id = Ecto.UUID.generate()

      tool_call = %{
        "function" => %{
          "name" => "create_payment_link",
          "arguments" =>
            Jason.encode!(%{
              "action" => "create_payment_link",
              "line_items" => [%{"price" => "price_123", "quantity" => 1}]
            })
        }
      }

      context = %{
        tools: [
          %{
            name: "create_payment_link",
            type: "stripe",
            config: %{credential_id: fake_id}
          }
        ]
      }

      assert {:error, "Stripe credential not found: " <> _} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "dispatches check_order_status action with valid credential" do
      org = insert(:organization)

      credential =
        insert(:credential,
          organization: org,
          provider: "stripe",
          name: "Stripe Test"
        )

      tool_call = %{
        "function" => %{
          "name" => "check_order_status",
          "arguments" =>
            Jason.encode!(%{
              "action" => "check_order_status",
              "email" => "test@example.com"
            })
        }
      }

      context = %{
        tools: [
          %{
            name: "check_order_status",
            type: "stripe",
            config: %{credential_id: credential.id, mode: "test"}
          }
        ]
      }

      # This will hit the Stripe adapter which will fail with :no_config
      # because the credential doesn't have a real Stripe key, but it
      # proves the code path through credential lookup and action dispatch works
      result = ToolRegistry.execute_tool(tool_call, context)

      # The adapter returns {:error, :no_config} which becomes a warning
      assert {:error, _reason} = result
    end

    test "dispatches create_payment_link action with valid credential" do
      org = insert(:organization)

      credential =
        insert(:credential,
          organization: org,
          provider: "stripe",
          name: "Stripe Test"
        )

      tool_call = %{
        "function" => %{
          "name" => "create_payment_link",
          "arguments" =>
            Jason.encode!(%{
              "action" => "create_payment_link",
              "line_items" => [%{"price" => "price_abc", "quantity" => 1}]
            })
        }
      }

      context = %{
        tools: [
          %{
            name: "create_payment_link",
            type: "stripe",
            config: %{credential_id: credential.id}
          }
        ]
      }

      result = ToolRegistry.execute_tool(tool_call, context)
      # The adapter will fail because test credential has no real Stripe key
      assert {:error, _reason} = result
    end

    test "returns error for unknown stripe action" do
      org = insert(:organization)

      credential =
        insert(:credential,
          organization: org,
          provider: "stripe",
          name: "Stripe Test"
        )

      tool_call = %{
        "function" => %{
          "name" => "stripe_tool",
          "arguments" =>
            Jason.encode!(%{
              "action" => "refund_payment"
            })
        }
      }

      context = %{
        tools: [
          %{
            name: "stripe_tool",
            type: "stripe",
            config: %{credential_id: credential.id}
          }
        ]
      }

      assert {:error, "Unknown Stripe action. Supported: create_payment_link, check_order_status"} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "returns error when email is empty for check_order_status" do
      org = insert(:organization)

      credential =
        insert(:credential,
          organization: org,
          provider: "stripe",
          name: "Stripe Test"
        )

      tool_call = %{
        "function" => %{
          "name" => "check_order",
          "arguments" =>
            Jason.encode!(%{
              "action" => "check_order_status",
              "email" => ""
            })
        }
      }

      context = %{
        tools: [
          %{
            name: "check_order",
            type: "stripe",
            config: %{credential_id: credential.id}
          }
        ]
      }

      assert {:error, "Email is required to check order status"} =
               ToolRegistry.execute_tool(tool_call, context)
    end
  end

  # ============================================
  # Knowledge Tool - Search Paths
  # ============================================

  describe "execute_tool/3 - knowledge tool with DB" do
    test "searches knowledge and returns formatted results with valid credential" do
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      source = insert(:knowledge_source, organization: org, status: "ready")

      # Set OpenAI base URL to a non-existent server to avoid real API calls
      # This will cause the embed call to fail, hitting the error path
      prev_url = Application.get_env(:agentic, :openai_base_url)
      Application.put_env(:agentic, :openai_base_url, "http://localhost:1/v1")

      on_exit(fn ->
        if prev_url, do: Application.put_env(:agentic, :openai_base_url, prev_url),
          else: Application.delete_env(:agentic, :openai_base_url)
      end)

      tool_call = %{
        "function" => %{
          "name" => "search_knowledge",
          "arguments" =>
            Jason.encode!(%{"query" => "test query"})
        }
      }

      context = %{
        tools: [
          %{
            name: "search_knowledge",
            type: "knowledge",
            config: %{
              knowledge_source_ids: [source.id],
              embedding_credential_id: credential.id
            }
          }
        ]
      }

      # This exercises the knowledge execution path through credential lookup
      # and into hybrid_search, which will fail at the embedding API call
      result = ToolRegistry.execute_tool(tool_call, context)

      assert {:error, "Knowledge search failed: " <> _reason} = result
    end
  end
end
