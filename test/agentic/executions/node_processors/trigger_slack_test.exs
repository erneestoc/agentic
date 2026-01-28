defmodule Agentic.Executions.NodeProcessors.TriggerSlackTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.TriggerSlack

  defp build_node do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "trigger_slack",
      name: "Test TriggerSlack",
      config: %{}
    }
  end

  describe "execute/2" do
    test "structures Slack event data from context" do
      node = build_node()

      context = %{
        "channel" => "C12345",
        "user" => "U67890",
        "text" => "Hello from Slack",
        "ts" => "1234567890.123456",
        "thread_ts" => "1234567890.000000",
        "team" => "T11111",
        "event_type" => "message"
      }

      assert {:ok, result} = TriggerSlack.execute(node, context)
      assert result.slack.channel == "C12345"
      assert result.slack.user == "U67890"
      assert result.slack.text == "Hello from Slack"
      assert result.slack.ts == "1234567890.123456"
      assert result.slack.thread_ts == "1234567890.000000"
      assert result.slack.team == "T11111"
      assert result.slack.event_type == "message"
      assert is_binary(result.slack.received_at)
    end

    test "defaults missing fields to empty strings" do
      node = build_node()
      context = %{}

      assert {:ok, result} = TriggerSlack.execute(node, context)
      assert result.slack.channel == ""
      assert result.slack.user == ""
      assert result.slack.text == ""
      assert result.slack.ts == ""
      assert result.slack.thread_ts == nil
      assert result.slack.team == ""
      assert result.slack.event_type == "message"
    end
  end
end
