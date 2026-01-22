defmodule Agentic.Executions.NodeProcessors.Behaviour do
  @moduledoc """
  Behaviour for node processors.
  """

  alias Agentic.Workflows.Node

  @callback execute(node :: Node.t(), context :: map()) ::
              {:ok, map()} | {:error, term()} | :skip
end
