defmodule Agentic.Executions.NodeProcessors.Default do
  @moduledoc """
  Default node processor that passes through input.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(node, context) do
    # Check for skip config
    if node.config["skip"] || node.config[:skip] do
      :skip
    else
      {:ok, %{output: context}}
    end
  end
end
