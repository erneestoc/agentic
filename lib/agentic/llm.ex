defmodule Agentic.LLM do
  @moduledoc """
  LLM client that routes requests to the appropriate provider adapter.
  """

  alias Agentic.LLM.{OpenAICompatible, Anthropic}
  alias Agentic.Agents.Agent
  alias Agentic.Credentials

  @doc """
  Sends a chat request to the LLM configured for the given agent.

  ## Options
    - :adapter - Override the adapter module (useful for testing with Mox)
  """
  def chat(%Agent{} = agent, messages, options \\ []) do
    config = build_config(agent)
    {adapter, options} = Keyword.pop(options, :adapter)
    adapter = adapter || get_adapter(agent.model_provider)

    options =
      options
      |> Keyword.put_new(:temperature, agent.temperature)
      |> maybe_put(:max_tokens, agent.max_tokens)

    # Prepend system prompt if configured
    messages =
      if agent.system_prompt do
        [%{role: "system", content: agent.system_prompt} | messages]
      else
        messages
      end

    adapter.chat(config, messages, options)
  end

  @doc """
  Sends a chat request with explicit config (for testing or direct usage).

  ## Options
    - :adapter - Override the adapter module (useful for testing with Mox)
  """
  def chat_with_config(provider, config, messages, options \\ []) do
    {adapter, options} = Keyword.pop(options, :adapter)
    adapter = adapter || get_adapter(provider)
    adapter.chat(config, messages, options)
  end

  @doc """
  Returns the adapter module for a given provider.
  """
  def get_adapter("openai_compatible"), do: OpenAICompatible
  def get_adapter("anthropic"), do: Anthropic
  def get_adapter(provider), do: raise("Unknown LLM provider: #{provider}")

  defp build_config(%Agent{credential: %{} = credential} = agent) do
    # Credential is preloaded
    %{
      api_key: Credentials.get_config_value(credential, "api_key"),
      base_url: Credentials.get_config_value(credential, "base_url"),
      model: agent.model_name
    }
  end

  defp build_config(%Agent{credential_id: nil} = agent) do
    # No credential, use settings (for local LM Studio, etc.)
    %{
      api_key: agent.settings["api_key"],
      base_url: agent.settings["base_url"] || "http://localhost:1234/v1",
      model: agent.model_name
    }
  end

  defp build_config(%Agent{credential_id: credential_id} = agent)
       when not is_nil(credential_id) do
    # Credential not preloaded, fetch it
    credential = Credentials.get_credential!(credential_id)

    %{
      api_key: Credentials.get_config_value(credential, "api_key"),
      base_url: Credentials.get_config_value(credential, "base_url"),
      model: agent.model_name
    }
  end

  defp maybe_put(opts, _key, nil), do: opts
  defp maybe_put(opts, key, value), do: Keyword.put_new(opts, key, value)
end
