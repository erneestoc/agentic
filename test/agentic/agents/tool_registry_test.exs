defmodule Agentic.Agents.ToolRegistryTest do
  use ExUnit.Case, async: true

  alias Agentic.Agents.ToolRegistry

  # ============================================
  # Tool Validation
  # ============================================

  describe "validate_tools/1" do
    test "validates a list of valid tools" do
      tools = [
        %{name: "search", type: "http", config: %{url: "https://example.com"}},
        %{name: "process", type: "function"}
      ]

      assert {:ok, ^tools} = ToolRegistry.validate_tools(tools)
    end

    test "returns error for invalid tool type" do
      tools = [%{name: "bad", type: "invalid"}]

      assert {:error, [%{tool: "bad", errors: ["invalid tool type: invalid"]}]} =
               ToolRegistry.validate_tools(tools)
    end

    test "returns error when tools is not a list" do
      assert {:error, [%{tool: "root", errors: ["tools must be a list"]}]} =
               ToolRegistry.validate_tools("not a list")
    end

    test "returns error for tool missing name" do
      tools = [%{type: "http", config: %{url: "https://example.com"}}]
      assert {:error, [%{errors: errors}]} = ToolRegistry.validate_tools(tools)
      assert "name is required" in errors
    end

    test "returns error for tool missing type" do
      tools = [%{name: "test"}]
      assert {:error, [%{tool: "test", errors: errors}]} = ToolRegistry.validate_tools(tools)
      assert "type is required" in errors
    end
  end

  describe "validate_tool/1" do
    test "validates knowledge tool type" do
      tool = %{name: "search_kb", type: "knowledge"}
      assert {:ok, ^tool} = ToolRegistry.validate_tool(tool)
    end

    test "validates stripe tool type" do
      tool = %{name: "stripe_pay", type: "stripe"}
      assert {:ok, ^tool} = ToolRegistry.validate_tool(tool)
    end

    test "validates all supported tool types" do
      tools_by_type = %{
        "http" => %{name: "test_http", type: "http", config: %{url: "https://example.com"}},
        "mcp" => %{name: "test_mcp", type: "mcp", config: %{server_id: "s1", tool_name: "t1"}},
        "function" => %{name: "test_function", type: "function"},
        "workflow" => %{name: "test_workflow", type: "workflow"},
        "knowledge" => %{name: "test_knowledge", type: "knowledge"},
        "stripe" => %{name: "test_stripe", type: "stripe"}
      }

      for {type, tool} <- tools_by_type do
        assert {:ok, _} = ToolRegistry.validate_tool(tool), "Expected #{type} to be valid"
      end
    end

    test "returns error for non-map input" do
      assert {:error, ["tool must be a map"]} = ToolRegistry.validate_tool("not a map")
    end

    test "validates http tool requires config.url" do
      tool = %{name: "api", type: "http", config: %{}}
      assert {:error, errors} = ToolRegistry.validate_tool(tool)
      assert "http tool requires config.url" in errors
    end

    test "validates mcp tool requires server_id and tool_name" do
      tool = %{name: "mcp_tool", type: "mcp", config: %{}}
      assert {:error, errors} = ToolRegistry.validate_tool(tool)
      assert "mcp tool requires config.server_id" in errors
      assert "mcp tool requires config.tool_name" in errors
    end
  end

  # ============================================
  # LLM Formatting
  # ============================================

  describe "format_for_llm/1" do
    test "formats map-based tools to OpenAI function calling format" do
      tools = [
        %{
          name: "search",
          description: "Search knowledge base",
          schema: %{
            parameters: %{
              type: "object",
              properties: %{query: %{type: "string"}}
            }
          }
        }
      ]

      result = ToolRegistry.format_for_llm(tools)

      assert [
               %{
                 type: "function",
                 function: %{
                   name: "search",
                   description: "Search knowledge base",
                   parameters: %{type: "object", properties: %{query: %{type: "string"}}}
                 }
               }
             ] = result
    end

    test "handles tools without schema" do
      tools = [%{name: "simple", description: "A simple tool"}]

      assert [%{type: "function", function: %{name: "simple", parameters: %{}}}] =
               ToolRegistry.format_for_llm(tools)
    end

    test "formats Tool struct using Tool.to_llm_format" do
      tool = %Agentic.Agents.Tool{
        name: "search_knowledge",
        description: "Search",
        schema: %{
          type: "function",
          function: %{
            name: "search_knowledge",
            description: "Search",
            parameters: %{type: "object", properties: %{}}
          }
        }
      }

      result = ToolRegistry.format_for_llm([tool])
      assert [%{type: "function", function: %{name: "search_knowledge"}}] = result
    end
  end

  # ============================================
  # Knowledge Tool Execution
  # ============================================

  describe "execute_tool/3 - knowledge tool" do
    test "returns error when no knowledge sources configured" do
      tool_call = %{
        "function" => %{
          "name" => "search_knowledge",
          "arguments" => Jason.encode!(%{"query" => "test query"})
        }
      }

      context = %{
        tools: [
          %{
            name: "search_knowledge",
            type: "knowledge",
            config: %{knowledge_source_ids: [], embedding_credential_id: "some-id"}
          }
        ]
      }

      assert {:error, "No knowledge sources configured for this tool"} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "returns error when knowledge source ids is empty list" do
      tool_call = %{
        "function" => %{
          "name" => "search_knowledge",
          "arguments" => %{"query" => "hello"}
        }
      }

      context = %{
        tools: [
          %{
            name: "search_knowledge",
            type: "knowledge",
            config: %{knowledge_source_ids: []}
          }
        ]
      }

      assert {:error, "No knowledge sources configured for this tool"} =
               ToolRegistry.execute_tool(tool_call, context)
    end
  end

  # ============================================
  # Stripe Tool Execution
  # ============================================

  describe "execute_tool/3 - stripe tool" do
    test "returns error when credential_id is missing" do
      tool_call = %{
        "function" => %{
          "name" => "create_payment_link",
          "arguments" => Jason.encode!(%{"action" => "create_payment_link", "line_items" => []})
        }
      }

      context = %{
        tools: [
          %{
            name: "create_payment_link",
            type: "stripe",
            config: %{credential_id: nil}
          }
        ]
      }

      assert {:error, "Stripe tool missing credential_id"} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "returns error when stripe tool has no config at all" do
      tool_call = %{
        "function" => %{
          "name" => "check_order_status",
          "arguments" =>
            Jason.encode!(%{"action" => "check_order_status", "email" => "test@example.com"})
        }
      }

      # Tool config without credential_id key
      context = %{
        tools: [
          %{
            name: "check_order_status",
            type: "stripe",
            config: %{}
          }
        ]
      }

      assert {:error, "Stripe tool missing credential_id"} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "returns error for unknown stripe action when credential is missing" do
      tool_call = %{
        "function" => %{
          "name" => "unknown_stripe",
          "arguments" => Jason.encode!(%{"action" => "unknown_action"})
        }
      }

      context = %{
        tools: [
          %{
            name: "unknown_stripe",
            type: "stripe",
            config: %{credential_id: nil}
          }
        ]
      }

      assert {:error, "Stripe tool missing credential_id"} =
               ToolRegistry.execute_tool(tool_call, context)
    end
  end

  # ============================================
  # Unknown Tool Execution
  # ============================================

  describe "execute_tool/3 - unknown tool" do
    test "returns error for unrecognized tool type" do
      tool_call = %{
        "function" => %{
          "name" => "mystery_tool",
          "arguments" => "{}"
        }
      }

      context = %{
        tools: [
          %{
            name: "mystery_tool",
            type: "imaginary"
          }
        ]
      }

      assert {:error, "Unknown tool type: imaginary"} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "infers function type for tool not in context" do
      # When a tool is not found in context tools, infer_tool_type returns "function"
      tool_call = %{
        "function" => %{
          "name" => "not_in_context",
          "arguments" => Jason.encode!(%{"key" => "value"})
        }
      }

      # Empty tool list - tool not found, inferred as "function"
      context = %{tools: []}

      assert {:ok, %{acknowledged: true, arguments: %{"key" => "value"}}} =
               ToolRegistry.execute_tool(tool_call, context)
    end
  end

  # ============================================
  # Argument Parsing
  # ============================================

  describe "execute_tool/3 - argument parsing" do
    test "parses JSON string arguments" do
      tool_call = %{
        "function" => %{
          "name" => "func_tool",
          "arguments" => Jason.encode!(%{"key" => "value"})
        }
      }

      context = %{tools: [%{name: "func_tool", type: "function"}]}

      assert {:ok, %{acknowledged: true, arguments: %{"key" => "value"}}} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "handles map arguments directly" do
      tool_call = %{
        "function" => %{
          "name" => "func_tool",
          "arguments" => %{"key" => "value"}
        }
      }

      context = %{tools: [%{name: "func_tool", type: "function"}]}

      assert {:ok, %{acknowledged: true, arguments: %{"key" => "value"}}} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "handles invalid JSON arguments gracefully" do
      tool_call = %{
        "function" => %{
          "name" => "func_tool",
          "arguments" => "not json"
        }
      }

      context = %{tools: [%{name: "func_tool", type: "function"}]}

      assert {:ok, %{acknowledged: true, arguments: %{"raw" => "not json"}}} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "defaults to empty map when arguments are missing" do
      tool_call = %{
        "function" => %{
          "name" => "func_tool"
        }
      }

      context = %{tools: [%{name: "func_tool", type: "function"}]}

      assert {:ok, %{acknowledged: true, arguments: %{}}} =
               ToolRegistry.execute_tool(tool_call, context)
    end
  end

  # ============================================
  # Workflow Tool Execution
  # ============================================

  describe "execute_tool/3 - workflow tool" do
    test "returns workflow_triggered with workflow_id" do
      tool_call = %{
        "function" => %{
          "name" => "run_workflow",
          "arguments" => Jason.encode!(%{"input" => "data"})
        }
      }

      context = %{
        tools: [
          %{
            name: "run_workflow",
            type: "workflow",
            config: %{workflow_id: "wf-123"}
          }
        ]
      }

      assert {:ok, %{workflow_triggered: "wf-123", input: %{"input" => "data"}}} =
               ToolRegistry.execute_tool(tool_call, context)
    end

    test "returns error when workflow_id is missing" do
      tool_call = %{
        "function" => %{
          "name" => "run_workflow",
          "arguments" => "{}"
        }
      }

      context = %{
        tools: [
          %{
            name: "run_workflow",
            type: "workflow",
            config: %{}
          }
        ]
      }

      assert {:error, "Workflow tool missing workflow_id"} =
               ToolRegistry.execute_tool(tool_call, context)
    end
  end

  # ============================================
  # Error Formatting
  # ============================================

  describe "format_error_for_llm/1" do
    test "formats HTTP status error" do
      result = ToolRegistry.format_error_for_llm({:error, %{status: 404, response: "Not found"}})
      assert result =~ "HTTP error 404"
      assert result =~ "Not found"
    end

    test "formats HTTP request error" do
      result = ToolRegistry.format_error_for_llm({:error, {:http_error, :timeout}})
      assert result =~ "HTTP request failed"
      assert result =~ "timeout"
    end

    test "formats string error" do
      result = ToolRegistry.format_error_for_llm({:error, "Something went wrong"})
      assert result == "Something went wrong"
    end

    test "formats generic error" do
      result = ToolRegistry.format_error_for_llm({:error, {:some, :error}})
      assert result =~ "some"
    end

    test "truncates long error messages" do
      long_message = String.duplicate("a", 600)
      result = ToolRegistry.format_error_for_llm({:error, long_message})
      # 500 + "..."
      assert String.length(result) <= 503
      assert String.ends_with?(result, "...")
    end
  end

  # ============================================
  # Parallel Execution (execute_tools)
  # ============================================

  describe "execute_tools/3" do
    test "executes multiple function tools in parallel" do
      tool_calls = [
        %{
          "id" => "call_1",
          "function" => %{"name" => "func_a", "arguments" => Jason.encode!(%{"x" => 1})}
        },
        %{
          "id" => "call_2",
          "function" => %{"name" => "func_b", "arguments" => Jason.encode!(%{"y" => 2})}
        }
      ]

      context = %{
        tools: [
          %{name: "func_a", type: "function"},
          %{name: "func_b", type: "function"}
        ]
      }

      results = ToolRegistry.execute_tools(tool_calls, context)

      assert length(results) == 2

      {id1, result1} = Enum.find(results, fn {id, _} -> id == "call_1" end)
      assert id1 == "call_1"
      assert {:ok, %{acknowledged: true, arguments: %{"x" => 1}}} = result1

      {id2, result2} = Enum.find(results, fn {id, _} -> id == "call_2" end)
      assert id2 == "call_2"
      assert {:ok, %{acknowledged: true, arguments: %{"y" => 2}}} = result2
    end

    test "generates id when tool_call has no id" do
      tool_calls = [
        %{"function" => %{"name" => "func_a", "arguments" => "{}"}}
      ]

      context = %{tools: [%{name: "func_a", type: "function"}]}

      results = ToolRegistry.execute_tools(tool_calls, context)
      assert [{id, {:ok, _}}] = results
      assert is_binary(id)
      # 8 bytes hex encoded
      assert String.length(id) == 16
    end
  end
end
