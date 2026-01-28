defmodule Agentic.Executions.NodeProcessors.TriggerScheduleTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.TriggerSchedule

  defp build_node do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "trigger_schedule",
      name: "Test TriggerSchedule",
      config: %{}
    }
  end

  describe "execute/2" do
    test "merges context with triggered_at timestamp" do
      node = build_node()
      context = %{"schedule" => "daily", "cron" => "0 9 * * *"}

      assert {:ok, result} = TriggerSchedule.execute(node, context)
      assert result.trigger["schedule"] == "daily"
      assert result.trigger["cron"] == "0 9 * * *"
      assert %DateTime{} = result.trigger.triggered_at
    end

    test "handles empty context" do
      node = build_node()
      context = %{}

      assert {:ok, result} = TriggerSchedule.execute(node, context)
      assert %DateTime{} = result.trigger.triggered_at
    end
  end
end
