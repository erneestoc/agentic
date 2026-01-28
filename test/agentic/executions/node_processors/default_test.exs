defmodule Agentic.Executions.NodeProcessors.DefaultTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.Default

  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "default",
      name: "Test Default",
      config: config
    }
  end

  describe "execute/2 passthrough" do
    test "passes context through as output" do
      node = build_node(%{})
      context = %{"data" => "value", "count" => 42}

      assert {:ok, %{output: ^context}} = Default.execute(node, context)
    end

    test "handles empty context" do
      node = build_node(%{})
      context = %{}

      assert {:ok, %{output: %{}}} = Default.execute(node, context)
    end
  end

  describe "execute/2 with skip config" do
    test "returns :skip when skip is true (string key)" do
      node = build_node(%{"skip" => true})
      context = %{"data" => "value"}

      assert :skip = Default.execute(node, context)
    end

    test "returns :skip when skip is true (atom key)" do
      node = build_node(%{skip: true})
      context = %{"data" => "value"}

      assert :skip = Default.execute(node, context)
    end

    test "passes through when skip is false" do
      node = build_node(%{"skip" => false})
      context = %{"data" => "value"}

      assert {:ok, %{output: ^context}} = Default.execute(node, context)
    end

    test "passes through when skip is nil" do
      node = build_node(%{"skip" => nil})
      context = %{"data" => "value"}

      assert {:ok, %{output: ^context}} = Default.execute(node, context)
    end
  end
end
