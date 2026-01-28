defmodule Agentic.Executions.NodeProcessors.TriggerSMSTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.TriggerSMS

  defp build_node do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "trigger_sms",
      name: "Test TriggerSMS",
      config: %{}
    }
  end

  describe "execute/2" do
    test "structures SMS data from context" do
      node = build_node()

      context = %{
        "from" => "+15551234567",
        "to" => "+15559876543",
        "body" => "Hello via SMS",
        "message_sid" => "SM1234567890"
      }

      assert {:ok, result} = TriggerSMS.execute(node, context)
      assert result.sms.from == "+15551234567"
      assert result.sms.to == "+15559876543"
      assert result.sms.body == "Hello via SMS"
      assert result.sms.message_sid == "SM1234567890"
      assert is_binary(result.sms.received_at)
    end

    test "handles missing fields as nil" do
      node = build_node()
      context = %{}

      assert {:ok, result} = TriggerSMS.execute(node, context)
      assert result.sms.from == nil
      assert result.sms.to == nil
      assert result.sms.body == nil
      assert result.sms.message_sid == nil
    end
  end
end
