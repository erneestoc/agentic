defmodule Agentic.Executions.NodeProcessors.AIPrompt do
  @moduledoc """
  Processor for AI Prompt nodes.

  Sends a prompt to an AI model and returns the response.
  This is a simpler version that doesn't require a pre-configured assistant.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.LLM

  @impl true
  def execute(node, context) do
    config = node.config

    prompt_template = config["prompt"] || config[:prompt] || ""
    model = config["model"] || config[:model] || "gpt-4o-mini"
    temperature = config["temperature"] || config[:temperature] || 0.7

    # Render the prompt with context variables
    prompt = render_template(prompt_template, context)

    # Build messages
    messages = [%{role: "user", content: prompt}]

    # Build config for the LLM adapter (for local LM Studio or OpenAI-compatible endpoints)
    llm_config = %{
      api_key: "lm-studio",  # Placeholder for local LM Studio
      base_url: "http://localhost:1234/v1",
      model: model
    }

    case LLM.chat_with_config("openai_compatible", llm_config, messages, temperature: temperature) do
      {:ok, response} ->
        {:ok, %{response: response.content}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp render_template(template, variables) do
    Enum.reduce(variables, template, fn
      {key, value}, acc when is_binary(key) ->
        String.replace(acc, "{{#{key}}}", to_string(value))

      {key, value}, acc when is_atom(key) ->
        String.replace(acc, "{{#{key}}}", to_string(value))

      _, acc ->
        acc
    end)
  end
end
