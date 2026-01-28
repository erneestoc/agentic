defmodule Agentic.Executions.NodeProcessors.TransformDataTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.TransformData

  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "transform_data",
      name: "Test TransformData",
      config: config
    }
  end

  describe "execute/2 with input_mapping" do
    test "extracts values from context using dot-path input mapping" do
      node =
        build_node(%{
          "input_mapping" => %{
            "user_name" => "user.name",
            "user_email" => "user.email"
          },
          "output_mapping" => %{}
        })

      context = %{
        "user" => %{"name" => "Alice", "email" => "alice@test.com"}
      }

      assert {:ok, %{output: output}} = TransformData.execute(node, context)
      # With empty output_mapping, output is an empty map
      assert output == %{}
    end

    test "maps input fields and transforms via output mapping" do
      node =
        build_node(%{
          "input_mapping" => %{
            "name" => "user.name",
            "score" => "result.score"
          },
          "output_mapping" => %{
            "display_name" => "name",
            "final_score" => "score"
          }
        })

      context = %{
        "user" => %{"name" => "Bob"},
        "result" => %{"score" => 95}
      }

      assert {:ok, %{output: output}} = TransformData.execute(node, context)
      assert output["display_name"] == "Bob"
      assert output["final_score"] == 95
    end
  end

  describe "execute/2 with missing fields" do
    test "returns nil for missing input paths" do
      node =
        build_node(%{
          "input_mapping" => %{
            "missing_field" => "nonexistent.path"
          },
          "output_mapping" => %{
            "result" => "missing_field"
          }
        })

      context = %{"other" => "data"}

      assert {:ok, %{output: output}} = TransformData.execute(node, context)
      assert output["result"] == nil
    end
  end

  describe "execute/2 with empty mappings" do
    test "returns empty output when both mappings are empty" do
      node = build_node(%{"input_mapping" => %{}, "output_mapping" => %{}})
      context = %{"data" => "value"}

      assert {:ok, %{output: %{}}} = TransformData.execute(node, context)
    end

    test "defaults to empty mappings when not configured" do
      node = build_node(%{})
      context = %{"data" => "value"}

      assert {:ok, %{output: %{}}} = TransformData.execute(node, context)
    end
  end

  describe "execute/2 with list path" do
    test "supports list-based path access" do
      node =
        build_node(%{
          "input_mapping" => %{
            "val" => ["nested", "key"]
          },
          "output_mapping" => %{
            "out" => "val"
          }
        })

      context = %{"nested" => %{"key" => "found"}}

      assert {:ok, %{output: output}} = TransformData.execute(node, context)
      assert output["out"] == "found"
    end
  end

  describe "execute/2 with non-string, non-list path" do
    test "returns entire data for non-path values" do
      node =
        build_node(%{
          "input_mapping" => %{
            "val" => 42
          },
          "output_mapping" => %{
            "out" => "val"
          }
        })

      context = %{"data" => "value"}

      assert {:ok, %{output: output}} = TransformData.execute(node, context)
      # Non-string, non-list path returns the data as-is
      assert output["out"] == context
    end
  end
end
