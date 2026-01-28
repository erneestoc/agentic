defmodule Agentic.Executions.NodeProcessors.MergeTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.Merge

  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "merge",
      name: "Test Merge",
      config: config
    }
  end

  describe "execute/2 with successful branches" do
    test "merges multiple branch outputs" do
      node = build_node(%{})

      context = %{
        "__merge_inputs__" => [
          %{"name" => "Alice", "source" => "branch1"},
          %{"email" => "alice@test.com", "source" => "branch2"}
        ]
      }

      assert {:ok, result} = Merge.execute(node, context)
      assert result.merged == true
      assert result.branch_count == 2
      assert result.result["name"] == "Alice"
      assert result.result["email"] == "alice@test.com"
    end

    test "last wins on conflicting keys" do
      node = build_node(%{})

      context = %{
        "__merge_inputs__" => [
          %{"key" => "first"},
          %{"key" => "second"}
        ]
      }

      assert {:ok, result} = Merge.execute(node, context)
      assert result.result["key"] == "second"
    end

    test "handles {:ok, output} wrapped branch outputs" do
      node = build_node(%{})

      context = %{
        "__merge_inputs__" => [
          {:ok, %{"a" => 1}},
          {:ok, %{"b" => 2}}
        ]
      }

      assert {:ok, result} = Merge.execute(node, context)
      assert result.result["a"] == 1
      assert result.result["b"] == 2
    end
  end

  describe "execute/2 with no branches" do
    test "returns empty result when no merge inputs" do
      node = build_node(%{})
      context = %{}

      assert {:ok, result} = Merge.execute(node, context)
      assert result.merged == true
      assert result.branch_count == 0
      assert result.result == %{}
    end

    test "returns empty result when merge inputs is empty list" do
      node = build_node(%{})
      context = %{"__merge_inputs__" => []}

      assert {:ok, result} = Merge.execute(node, context)
      assert result.merged == true
      assert result.branch_count == 0
      assert result.result == %{}
    end
  end

  describe "execute/2 with branch errors" do
    test "fails when branch has error and fail_on_branch_error is true" do
      node = build_node(%{"fail_on_branch_error" => true})

      context = %{
        "__merge_inputs__" => [
          %{"a" => 1},
          {:error, "branch failed"}
        ]
      }

      assert {:error, _message} = Merge.execute(node, context)
    end

    test "defaults to fail on branch error" do
      node = build_node(%{})

      context = %{
        "__merge_inputs__" => [
          {:error, "something went wrong"}
        ]
      }

      assert {:error, _message} = Merge.execute(node, context)
    end

    test "succeeds with errors when fail_on_branch_error is false" do
      node = build_node(%{"fail_on_branch_error" => false})

      context = %{
        "__merge_inputs__" => [
          %{"a" => 1},
          {:error, "branch failed"},
          %{"b" => 2}
        ]
      }

      assert {:ok, result} = Merge.execute(node, context)
      assert result.merged == true
      assert result.branch_count == 3
      assert result.result["a"] == 1
      assert result.result["b"] == 2
    end
  end

  describe "execute/2 with atom key config" do
    test "reads fail_on_branch_error from atom key" do
      node = build_node(%{fail_on_branch_error: false})

      context = %{
        "__merge_inputs__" => [
          {:error, "branch failed"},
          %{"a" => 1}
        ]
      }

      assert {:ok, result} = Merge.execute(node, context)
      assert result.merged == true
    end
  end
end
