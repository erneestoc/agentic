defmodule Agentic.Executions.NodeProcessors.TriggerWhatsAppTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.TriggerWhatsApp

  defp build_node do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "trigger_whatsapp",
      name: "Test TriggerWhatsApp",
      config: %{}
    }
  end

  describe "execute/2" do
    test "passes context through as message" do
      node = build_node()
      context = %{"from" => "+15551234567", "body" => "Hello via WhatsApp"}

      assert {:ok, result} = TriggerWhatsApp.execute(node, context)
      assert result.message == context
    end

    test "handles empty context" do
      node = build_node()
      context = %{}

      assert {:ok, result} = TriggerWhatsApp.execute(node, context)
      assert result.message == %{}
    end
  end
end
