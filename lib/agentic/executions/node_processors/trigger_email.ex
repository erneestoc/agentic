defmodule Agentic.Executions.NodeProcessors.TriggerEmail do
  @moduledoc """
  Processor for email trigger nodes.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(_node, context) do
    {:ok, %{email: context}}
  end
end
