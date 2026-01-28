defmodule Agentic.Executions.NodeProcessors.ConditionTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.Condition

  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "condition",
      name: "Test Condition",
      config: config
    }
  end

  describe "execute/2 with == operator" do
    test "returns true when string values match" do
      node = build_node(%{"field" => "status", "operator" => "==", "value" => "active"})
      context = %{"status" => "active"}

      assert {:ok, %{result: true, true: true, false: false}} = Condition.execute(node, context)
    end

    test "returns false when string values differ" do
      node = build_node(%{"field" => "status", "operator" => "==", "value" => "active"})
      context = %{"status" => "inactive"}

      assert {:ok, %{result: false, true: false, false: true}} = Condition.execute(node, context)
    end

    test "coerces numbers to strings for equality" do
      node = build_node(%{"field" => "count", "operator" => "==", "value" => "5"})
      context = %{"count" => 5}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end
  end

  describe "execute/2 with != operator" do
    test "returns true when values differ" do
      node = build_node(%{"field" => "status", "operator" => "!=", "value" => "active"})
      context = %{"status" => "inactive"}

      assert {:ok, %{result: true, true: true, false: false}} = Condition.execute(node, context)
    end

    test "returns false when values match" do
      node = build_node(%{"field" => "status", "operator" => "!=", "value" => "active"})
      context = %{"status" => "active"}

      assert {:ok, %{result: false, true: false, false: true}} = Condition.execute(node, context)
    end
  end

  describe "execute/2 with numeric operators" do
    test "> returns true when field is greater" do
      node = build_node(%{"field" => "count", "operator" => ">", "value" => 5})
      context = %{"count" => 10}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end

    test "> returns false when field is less" do
      node = build_node(%{"field" => "count", "operator" => ">", "value" => 10})
      context = %{"count" => 5}

      assert {:ok, %{result: false}} = Condition.execute(node, context)
    end

    test "< returns true when field is less" do
      node = build_node(%{"field" => "count", "operator" => "<", "value" => 10})
      context = %{"count" => 5}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end

    test ">= returns true when field equals value" do
      node = build_node(%{"field" => "count", "operator" => ">=", "value" => 5})
      context = %{"count" => 5}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end

    test "<= returns true when field equals value" do
      node = build_node(%{"field" => "count", "operator" => "<=", "value" => 5})
      context = %{"count" => 5}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end

    test "compares string numbers correctly" do
      node = build_node(%{"field" => "count", "operator" => ">", "value" => "3"})
      context = %{"count" => "10"}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end

    test "non-parseable string becomes 0" do
      node = build_node(%{"field" => "count", "operator" => ">", "value" => 0})
      context = %{"count" => "not_a_number"}

      assert {:ok, %{result: false}} = Condition.execute(node, context)
    end
  end

  describe "execute/2 with contains operator" do
    test "returns true when string contains substring" do
      node = build_node(%{"field" => "email", "operator" => "contains", "value" => "@gmail"})
      context = %{"email" => "user@gmail.com"}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end

    test "returns false when string does not contain substring" do
      node = build_node(%{"field" => "email", "operator" => "contains", "value" => "@yahoo"})
      context = %{"email" => "user@gmail.com"}

      assert {:ok, %{result: false}} = Condition.execute(node, context)
    end

    test "returns true when list contains value" do
      node = build_node(%{"field" => "tags", "operator" => "contains", "value" => "vip"})
      context = %{"tags" => ["new", "vip", "active"]}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end

    test "returns false when list does not contain value" do
      node = build_node(%{"field" => "tags", "operator" => "contains", "value" => "premium"})
      context = %{"tags" => ["new", "vip", "active"]}

      assert {:ok, %{result: false}} = Condition.execute(node, context)
    end
  end

  describe "execute/2 with nested field paths" do
    test "accesses nested field values via dot notation" do
      node = build_node(%{"field" => "input.data.count", "operator" => ">", "value" => 5})
      context = %{"input" => %{"data" => %{"count" => 10}}}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end

    test "returns false for missing nested fields" do
      node = build_node(%{"field" => "input.data.missing", "operator" => "==", "value" => "test"})
      context = %{"input" => %{"data" => %{"count" => 10}}}

      assert {:ok, %{result: false}} = Condition.execute(node, context)
    end
  end

  describe "execute/2 edge cases" do
    test "handles nil field value" do
      node = build_node(%{"field" => "missing", "operator" => "==", "value" => ""})
      context = %{"other" => "data"}

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end

    test "unknown operator returns false" do
      node = build_node(%{"field" => "status", "operator" => "unknown_op", "value" => "test"})
      context = %{"status" => "test"}

      assert {:ok, %{result: false}} = Condition.execute(node, context)
    end

    test "non-string field with scalar context falls back to context value" do
      node = build_node(%{"field" => nil, "operator" => "==", "value" => "test"})
      # scalar context can be to_string'd safely
      context = "test"

      assert {:ok, %{result: true}} = Condition.execute(node, context)
    end
  end
end
