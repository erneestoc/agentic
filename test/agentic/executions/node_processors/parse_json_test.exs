defmodule Agentic.Executions.NodeProcessors.ParseJsonTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.ParseJson

  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "parse_json",
      name: "Test ParseJson",
      config: config
    }
  end

  describe "execute/2 with map context" do
    test "extracts single value with json_path" do
      node = build_node(%{"json_path" => "$.name"})
      context = %{"name" => "Alice", "age" => 30}

      assert {:ok, %{result: "Alice"}} = ParseJson.execute(node, context)
    end

    test "extracts nested value" do
      node = build_node(%{"json_path" => "$.user.name"})
      context = %{"user" => %{"name" => "Bob", "email" => "bob@test.com"}}

      assert {:ok, %{result: "Bob"}} = ParseJson.execute(node, context)
    end

    test "returns nil for missing path" do
      node = build_node(%{"json_path" => "$.missing"})
      context = %{"name" => "Alice"}

      assert {:ok, %{result: nil}} = ParseJson.execute(node, context)
    end

    test "extracts value from array by index" do
      node = build_node(%{"json_path" => "$.users[0].name"})

      context = %{
        "users" => [
          %{"name" => "Alice"},
          %{"name" => "Bob"}
        ]
      }

      assert {:ok, %{result: "Alice"}} = ParseJson.execute(node, context)
    end

    test "returns error for unsupported jsonpath wildcard syntax" do
      node = build_node(%{"json_path" => "$.users[*].name"})

      context = %{
        "users" => [
          %{"name" => "Alice"},
          %{"name" => "Bob"}
        ]
      }

      assert {:error, {:invalid_json_path, _reason}} = ParseJson.execute(node, context)
    end
  end

  describe "execute/2 with source_field" do
    test "parses JSON from specific field" do
      node = build_node(%{"json_path" => "$.name", "source_field" => "raw_json"})
      context = %{"raw_json" => ~s({"name": "Charlie", "age": 25})}

      assert {:ok, %{result: "Charlie"}} = ParseJson.execute(node, context)
    end

    test "parses nested source_field via dot notation" do
      node = build_node(%{"json_path" => "$.count", "source_field" => "data.payload"})
      context = %{"data" => %{"payload" => %{"count" => 42}}}

      assert {:ok, %{result: 42}} = ParseJson.execute(node, context)
    end
  end

  describe "execute/2 with JSON string parsing" do
    test "parses valid JSON string automatically" do
      node = build_node(%{"json_path" => "$.key", "source_field" => "json_str"})
      context = %{"json_str" => ~s({"key": "value"})}

      assert {:ok, %{result: "value"}} = ParseJson.execute(node, context)
    end

    test "returns error for invalid JSON string" do
      node = build_node(%{"json_path" => "$.key", "source_field" => "json_str"})
      context = %{"json_str" => "not valid json {{{"}

      assert {:error, :invalid_json} = ParseJson.execute(node, context)
    end
  end

  describe "execute/2 edge cases" do
    test "handles nil source data" do
      node = build_node(%{"json_path" => "$.key", "source_field" => "missing"})
      context = %{"other" => "data"}

      assert {:ok, %{result: nil}} = ParseJson.execute(node, context)
    end

    test "handles empty source_field string as full context" do
      node = build_node(%{"json_path" => "$.name", "source_field" => ""})
      context = %{"name" => "Test"}

      assert {:ok, %{result: "Test"}} = ParseJson.execute(node, context)
    end

    test "handles nil source_field as full context" do
      node = build_node(%{"json_path" => "$.name", "source_field" => nil})
      context = %{"name" => "Test"}

      assert {:ok, %{result: "Test"}} = ParseJson.execute(node, context)
    end

    test "returns error for unsupported source type" do
      node = build_node(%{"json_path" => "$.key", "source_field" => "num"})
      context = %{"num" => 42}

      assert {:error, :unsupported_source_type} = ParseJson.execute(node, context)
    end
  end
end
