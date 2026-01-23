defmodule Agentic.Executions.NodeProcessors.TriggerSlack do
  @moduledoc """
  Processor for Slack trigger nodes.

  Structures incoming Slack event data for downstream workflow nodes.
  Called when a workflow is triggered by a Slack message or event.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(_node, context) do
    slack_data = %{
      channel: context["channel"] || "",
      user: context["user"] || "",
      text: context["text"] || "",
      ts: context["ts"] || "",
      thread_ts: context["thread_ts"],
      team: context["team"] || "",
      event_type: context["event_type"] || "message",
      received_at: DateTime.utc_now() |> DateTime.to_iso8601()
    }

    {:ok, %{slack: slack_data}}
  end
end
