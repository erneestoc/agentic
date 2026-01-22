defmodule Agentic.Executions.NodeProcessors.TriggerSchedule do
  @moduledoc """
  Processor for schedule trigger nodes.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(_node, context) do
    {:ok, %{trigger: Map.merge(context, %{triggered_at: DateTime.utc_now()})}}
  end
end
