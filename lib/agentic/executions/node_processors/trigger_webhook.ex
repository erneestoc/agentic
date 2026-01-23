defmodule Agentic.Executions.NodeProcessors.TriggerWebhook do
  @moduledoc """
  Processor for webhook trigger nodes.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(_node, context) do
    # Webhook trigger passes through all trigger data under structured keys
    # This makes the data accessible in downstream nodes via context paths
    # - webhook.body: the full request body from the HTTP POST
    # - webhook.received_at: timestamp for tracking when webhook was received

    result = %{
      webhook: %{
        body: context,
        received_at: DateTime.utc_now() |> DateTime.to_iso8601()
      }
    }

    {:ok, result}
  end
end
