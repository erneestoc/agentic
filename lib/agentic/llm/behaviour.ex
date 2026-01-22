defmodule Agentic.LLM.Behaviour do
  @moduledoc """
  Behaviour for LLM provider adapters.
  """

  @type message :: %{
          role: String.t(),
          content: String.t() | nil,
          tool_calls: list(map()) | nil,
          tool_results: list(map()) | nil
        }

  @type tool :: %{
          type: String.t(),
          function: %{
            name: String.t(),
            description: String.t(),
            parameters: map()
          }
        }

  @type chat_options :: [
          tools: list(tool()),
          temperature: float(),
          max_tokens: integer(),
          stream: boolean()
        ]

  @type chat_response :: %{
          content: String.t() | nil,
          tool_calls: list(map()),
          model: String.t(),
          usage: %{
            prompt_tokens: integer(),
            completion_tokens: integer(),
            total_tokens: integer()
          }
        }

  @callback chat(
              config :: map(),
              messages :: list(message()),
              options :: chat_options()
            ) :: {:ok, chat_response()} | {:error, term()}
end
