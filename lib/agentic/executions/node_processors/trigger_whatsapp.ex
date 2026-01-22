defmodule Agentic.Executions.NodeProcessors.TriggerWhatsApp do
  @moduledoc """
  Processor for WhatsApp trigger nodes.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(_node, context) do
    {:ok, %{message: context}}
  end
end
