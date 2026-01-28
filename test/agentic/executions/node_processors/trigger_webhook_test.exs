defmodule Agentic.Executions.NodeProcessors.TriggerWebhookTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.TriggerWebhook

  defp build_node do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "trigger_webhook",
      name: "Test TriggerWebhook",
      config: %{}
    }
  end

  describe "execute/2" do
    test "passes context through as webhook body" do
      node = build_node()
      context = %{"event" => "order.created", "data" => %{"id" => 123}}

      assert {:ok, result} = TriggerWebhook.execute(node, context)
      assert result.webhook.body == context
      assert is_binary(result.webhook.received_at)
    end

    test "handles empty context" do
      node = build_node()
      context = %{}

      assert {:ok, result} = TriggerWebhook.execute(node, context)
      assert result.webhook.body == %{}
    end
  end
end
