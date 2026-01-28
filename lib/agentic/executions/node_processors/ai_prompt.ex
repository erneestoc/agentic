defmodule Agentic.Executions.NodeProcessors.AIPrompt do
  @moduledoc """
  Processor for AI Prompt nodes.

  Sends a prompt to an AI model and returns the response.
  This is a simpler version that doesn't require a pre-configured assistant.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Credentials
  alias Agentic.LLM

  @impl true
  def execute(node, context) do
    config = node.config

    prompt_template = config["prompt"] || config[:prompt] || ""
    model = config["model"] || config[:model] || "gpt-4o-mini"
    temperature = config["temperature"] || config[:temperature] || 0.7
    credential_id = config["credential_id"] || config[:credential_id]
    adapter = config["llm_adapter"] || config[:llm_adapter]

    # Render the prompt with context variables
    prompt = render_template(prompt_template, context)

    # Build messages
    messages = [%{role: "user", content: prompt}]

    with {:ok, llm_config} <- build_llm_config(credential_id, model) do
      opts =
        if adapter,
          do: [adapter: adapter, temperature: temperature],
          else: [temperature: temperature]

      case LLM.chat_with_config(llm_config.provider, llm_config, messages, opts) do
        {:ok, response} ->
          {:ok, %{response: response.content}}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  defp build_llm_config(nil, model) do
    # No credential - use local LM Studio (development only)
    {:ok,
     %{
       provider: "openai_compatible",
       api_key: "lm-studio",
       base_url: "http://localhost:1234/v1",
       model: model
     }}
  end

  defp build_llm_config(credential_id, model) do
    credential = Credentials.get_credential!(credential_id)

    case Credentials.get_config(credential) do
      {:ok, config} ->
        {:ok,
         %{
           provider: credential.provider,
           api_key: config["api_key"],
           base_url: config["base_url"],
           model: model
         }}

      {:error, reason} ->
        {:error, {:credential_error, reason}}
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
