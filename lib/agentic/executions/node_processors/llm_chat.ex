defmodule Agentic.Executions.NodeProcessors.LLMChat do
  @moduledoc """
  Processor for LLM chat nodes.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Agents
  alias Agentic.LLM

  @impl true
  def execute(node, context) do
    config = node.config

    agent_id = config["agent_id"] || config[:agent_id]
    prompt_template = config["prompt_template"] || config[:prompt_template] || ""
    variables = config["variables"] || config[:variables] || %{}

    # Get the agent
    agent = Agents.get_agent_with_config!(agent_id)

    # Render the prompt with context and variables
    merged_variables = Map.merge(variables, context)
    prompt = render_template(prompt_template, merged_variables)

    # Build messages
    messages = [%{role: "user", content: prompt}]

    # Get tools if configured
    tools = Agents.tools_for_llm(agent)

    case LLM.chat(agent, messages, tools: tools) do
      {:ok, response} ->
        {:ok, %{response: response.content, tool_calls: response.tool_calls}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp render_template(template, variables) do
    Enum.reduce(variables, template, fn {key, value}, acc ->
      String.replace(acc, "{{#{key}}}", to_string(value))
    end)
  end
end
