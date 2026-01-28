defmodule Agentic.Executions.ExpressionEvalTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.ExpressionEval

  describe "evaluate/3 with == operator" do
    test "returns true for matching strings" do
      assert ExpressionEval.evaluate("hello", "==", "hello") == true
    end

    test "returns false for non-matching strings" do
      assert ExpressionEval.evaluate("hello", "==", "world") == false
    end

    test "coerces integer to string for comparison" do
      assert ExpressionEval.evaluate(42, "==", "42") == true
    end

    test "coerces float to string for comparison" do
      assert ExpressionEval.evaluate(3.14, "==", "3.14") == true
    end

    test "nil coerces to empty string" do
      assert ExpressionEval.evaluate(nil, "==", "") == true
    end
  end

  describe "evaluate/3 with != operator" do
    test "returns true for different strings" do
      assert ExpressionEval.evaluate("hello", "!=", "world") == true
    end

    test "returns false for matching strings" do
      assert ExpressionEval.evaluate("hello", "!=", "hello") == false
    end
  end

  describe "evaluate/3 with > operator" do
    test "compares numbers correctly" do
      assert ExpressionEval.evaluate(10, ">", 5) == true
      assert ExpressionEval.evaluate(5, ">", 10) == false
      assert ExpressionEval.evaluate(5, ">", 5) == false
    end

    test "parses numeric strings" do
      assert ExpressionEval.evaluate("10", ">", "5") == true
    end

    test "non-numeric string becomes 0" do
      assert ExpressionEval.evaluate("abc", ">", 0) == false
    end
  end

  describe "evaluate/3 with < operator" do
    test "compares numbers correctly" do
      assert ExpressionEval.evaluate(5, "<", 10) == true
      assert ExpressionEval.evaluate(10, "<", 5) == false
    end
  end

  describe "evaluate/3 with >= operator" do
    test "returns true when greater" do
      assert ExpressionEval.evaluate(10, ">=", 5) == true
    end

    test "returns true when equal" do
      assert ExpressionEval.evaluate(5, ">=", 5) == true
    end

    test "returns false when less" do
      assert ExpressionEval.evaluate(3, ">=", 5) == false
    end
  end

  describe "evaluate/3 with <= operator" do
    test "returns true when less" do
      assert ExpressionEval.evaluate(3, "<=", 5) == true
    end

    test "returns true when equal" do
      assert ExpressionEval.evaluate(5, "<=", 5) == true
    end

    test "returns false when greater" do
      assert ExpressionEval.evaluate(10, "<=", 5) == false
    end
  end

  describe "evaluate/3 with contains operator" do
    test "returns true when string contains substring" do
      assert ExpressionEval.evaluate("hello world", "contains", "world") == true
    end

    test "returns false when string does not contain substring" do
      assert ExpressionEval.evaluate("hello world", "contains", "xyz") == false
    end

    test "returns true when list contains value" do
      assert ExpressionEval.evaluate(["a", "b", "c"], "contains", "b") == true
    end

    test "returns false when list does not contain value" do
      assert ExpressionEval.evaluate(["a", "b", "c"], "contains", "d") == false
    end

    test "returns false for non-string, non-list field value" do
      assert ExpressionEval.evaluate(42, "contains", "4") == false
    end
  end

  describe "evaluate/3 with regex operator" do
    test "returns true for matching regex pattern" do
      assert ExpressionEval.evaluate("test@email.com", "regex", ".*@.*\\.com") == true
    end

    test "returns false for non-matching regex pattern" do
      assert ExpressionEval.evaluate("test@email.org", "regex", ".*@.*\\.com$") == false
    end

    test "returns false for invalid regex pattern" do
      assert ExpressionEval.evaluate("test", "regex", "[invalid") == false
    end

    test "returns false for non-string field value" do
      assert ExpressionEval.evaluate(42, "regex", "\\d+") == false
    end
  end

  describe "evaluate/3 with unknown operator" do
    test "returns false for unknown operator" do
      assert ExpressionEval.evaluate("test", "unknown", "test") == false
    end
  end

  describe "get_field_value/2" do
    test "retrieves top-level string key" do
      assert ExpressionEval.get_field_value(%{"name" => "Alice"}, "name") == "Alice"
    end

    test "retrieves nested value via dot notation" do
      context = %{"user" => %{"name" => "Alice"}}
      assert ExpressionEval.get_field_value(context, "user.name") == "Alice"
    end

    test "retrieves deeply nested value" do
      context = %{"a" => %{"b" => %{"c" => 42}}}
      assert ExpressionEval.get_field_value(context, "a.b.c") == 42
    end

    test "returns nil for missing field" do
      assert ExpressionEval.get_field_value(%{"name" => "Alice"}, "missing") == nil
    end

    test "returns nil for missing nested field" do
      context = %{"user" => %{"name" => "Alice"}}
      assert ExpressionEval.get_field_value(context, "user.email") == nil
    end

    test "returns context when field is nil" do
      context = %{"data" => "value"}
      assert ExpressionEval.get_field_value(context, nil) == context
    end

    test "returns nil when intermediate path does not exist" do
      context = %{"user" => "not_a_map"}
      assert ExpressionEval.get_field_value(context, "user.name") == nil
    end
  end
end
