defmodule Agentic.Executions.NodeProcessors.TriggerWebhook do
  @moduledoc """
  Processor for webhook trigger nodes.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(_node, context) do
    # Webhook triggers pass through the trigger data
    {:ok, %{data: context}}
  end
end
