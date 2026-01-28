defmodule Agentic.Executions.NodeProcessors.LoopTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.Loop

  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "loop",
      name: "Test Loop",
      config: config
    }
  end

  describe "execute/2 with valid items" do
    test "returns loop signal with items array" do
      node = build_node(%{"items_field" => "users"})
      context = %{"users" => ["Alice", "Bob", "Charlie"]}

      assert {:ok, result} = Loop.execute(node, context)
      assert result.__loop__ == true
      assert result.items == ["Alice", "Bob", "Charlie"]
      assert result.item_count == 3
      assert result.item_variable == "loop.item"
      assert result.index_variable == "loop.index"
    end

    test "uses custom item_variable and index_variable" do
      node =
        build_node(%{
          "items_field" => "items",
          "item_variable" => "current_item",
          "index_variable" => "current_index"
        })

      context = %{"items" => [1, 2]}

      assert {:ok, result} = Loop.execute(node, context)
      assert result.item_variable == "current_item"
      assert result.index_variable == "current_index"
    end

    test "handles nested items_field via dot notation" do
      node = build_node(%{"items_field" => "data.records"})
      context = %{"data" => %{"records" => [%{"id" => 1}, %{"id" => 2}]}}

      assert {:ok, result} = Loop.execute(node, context)
      assert result.item_count == 2
    end
  end

  describe "execute/2 with empty array" do
    test "returns loop signal with empty items" do
      node = build_node(%{"items_field" => "items"})
      context = %{"items" => []}

      assert {:ok, result} = Loop.execute(node, context)
      assert result.__loop__ == true
      assert result.items == []
      assert result.item_count == 0
    end
  end

  describe "execute/2 error cases" do
    test "returns error when items_field is nil" do
      node = build_node(%{})
      context = %{"items" => [1, 2, 3]}

      assert {:error, "Loop node requires 'items_field' configuration"} =
               Loop.execute(node, context)
    end

    test "returns error when items_field points to non-array" do
      node = build_node(%{"items_field" => "count"})
      context = %{"count" => 42}

      assert {:error, "Loop items field 'count' is not an array"} =
               Loop.execute(node, context)
    end

    test "returns error when items_field points to string" do
      node = build_node(%{"items_field" => "name"})
      context = %{"name" => "not an array"}

      assert {:error, "Loop items field 'name' is not an array"} =
               Loop.execute(node, context)
    end
  end

  describe "execute/2 with missing field" do
    test "treats missing field as empty list" do
      node = build_node(%{"items_field" => "missing"})
      context = %{"other" => "data"}

      assert {:ok, result} = Loop.execute(node, context)
      assert result.items == []
      assert result.item_count == 0
    end
  end
end
