defmodule Agentic.Executions.NodeProcessors.SwitchTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.Switch

  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "switch",
      name: "Test Switch",
      config: config
    }
  end

  describe "execute/2 single match mode" do
    test "matches first matching case and stops" do
      node =
        build_node(%{
          "field" => "status",
          "cases" => [
            %{"value" => "active", "operator" => "==", "branch" => "active_branch"},
            %{"value" => "active", "operator" => "==", "branch" => "duplicate_branch"},
            %{"value" => "inactive", "operator" => "==", "branch" => "inactive_branch"}
          ]
        })

      context = %{"status" => "active"}

      assert {:ok, result} = Switch.execute(node, context)
      assert result.matched_branches == ["active_branch"]
      assert result.active_branch == true
      refute Map.has_key?(result, :duplicate_branch)
    end

    test "returns default when no cases match" do
      node =
        build_node(%{
          "field" => "status",
          "cases" => [
            %{"value" => "active", "operator" => "==", "branch" => "active_branch"}
          ]
        })

      context = %{"status" => "unknown"}

      assert {:ok, result} = Switch.execute(node, context)
      assert result.matched_branches == []
      assert result.default == true
    end

    test "matches with numeric comparison" do
      node =
        build_node(%{
          "field" => "score",
          "cases" => [
            %{"value" => 50, "operator" => ">=", "branch" => "pass"},
            %{"value" => 50, "operator" => "<", "branch" => "fail"}
          ]
        })

      context = %{"score" => 75}

      assert {:ok, result} = Switch.execute(node, context)
      assert result.matched_branches == ["pass"]
      assert result.pass == true
    end
  end

  describe "execute/2 multi-match mode" do
    test "matches all matching cases when multi_match is true" do
      node =
        build_node(%{
          "field" => "score",
          "multi_match" => true,
          "cases" => [
            %{"value" => 50, "operator" => ">=", "branch" => "above_50"},
            %{"value" => 70, "operator" => ">=", "branch" => "above_70"},
            %{"value" => 90, "operator" => ">=", "branch" => "above_90"}
          ]
        })

      context = %{"score" => 80}

      assert {:ok, result} = Switch.execute(node, context)
      assert result.matched_branches == ["above_50", "above_70"]
      assert result.above_50 == true
      assert result.above_70 == true
      refute Map.has_key?(result, :above_90)
    end
  end

  describe "execute/2 with nested fields" do
    test "accesses nested field values via dot notation" do
      node =
        build_node(%{
          "field" => "user.role",
          "cases" => [
            %{"value" => "admin", "operator" => "==", "branch" => "admin_path"},
            %{"value" => "user", "operator" => "==", "branch" => "user_path"}
          ]
        })

      context = %{"user" => %{"role" => "admin"}}

      assert {:ok, result} = Switch.execute(node, context)
      assert result.matched_branches == ["admin_path"]
      assert result.admin_path == true
    end
  end

  describe "execute/2 with default operator" do
    test "uses == as default operator when none specified" do
      node =
        build_node(%{
          "field" => "color",
          "cases" => [
            %{"value" => "red", "branch" => "red_path"},
            %{"value" => "blue", "branch" => "blue_path"}
          ]
        })

      context = %{"color" => "blue"}

      assert {:ok, result} = Switch.execute(node, context)
      assert result.matched_branches == ["blue_path"]
      assert result.blue_path == true
    end
  end

  describe "execute/2 edge cases" do
    test "handles empty cases list" do
      node = build_node(%{"field" => "status", "cases" => []})
      context = %{"status" => "active"}

      assert {:ok, result} = Switch.execute(node, context)
      assert result.matched_branches == []
      assert result.default == true
    end

    test "handles nil cases" do
      node = build_node(%{"field" => "status"})
      context = %{"status" => "active"}

      assert {:ok, result} = Switch.execute(node, context)
      assert result.matched_branches == []
      assert result.default == true
    end
  end
end
