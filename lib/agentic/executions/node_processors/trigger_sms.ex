defmodule Agentic.Executions.NodeProcessors.TriggerSMS do
  @moduledoc """
  Processor for SMS trigger nodes.

  Structures the incoming SMS data from Twilio webhook for downstream access.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(_node, context) do
    # Structure the trigger data for downstream access
    # Context contains: from, to, body, message_sid from the webhook
    {:ok,
     %{
       sms: %{
         from: context["from"],
         to: context["to"],
         body: context["body"],
         message_sid: context["message_sid"],
         received_at: DateTime.utc_now() |> DateTime.to_iso8601()
       }
     }}
  end
end
