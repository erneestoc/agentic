defmodule Agentic.LLM.OpenAICompatible do
  @moduledoc """
  Adapter for OpenAI-compatible APIs (OpenAI, LM Studio, etc.)
  """

  @behaviour Agentic.LLM.Behaviour

  require Logger

  @default_base_url "https://api.openai.com/v1"

  @impl true
  def chat(config, messages, options \\ []) do
    base_url = config[:base_url] || config["base_url"] || @default_base_url
    api_key = config[:api_key] || config["api_key"]
    model = config[:model] || config["model"]

    url = "#{base_url}/chat/completions"

    body = build_request_body(model, messages, options)

    headers = build_headers(api_key)

    case Req.post(url, json: body, headers: headers, receive_timeout: 120_000) do
      {:ok, %{status: 200, body: response_body}} ->
        parse_response(response_body)

      {:ok, %{status: status, body: body}} ->
        Logger.error("OpenAI API error: status=#{status} body=#{inspect(body)}")
        {:error, {:api_error, status, body}}

      {:error, reason} ->
        Logger.error("OpenAI API request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  defp build_request_body(model, messages, options) do
    body = %{
      model: model,
      messages: format_messages(messages)
    }

    body =
      if tools = Keyword.get(options, :tools), do: Map.put(body, :tools, tools), else: body

    body =
      if temp = Keyword.get(options, :temperature),
        do: Map.put(body, :temperature, temp),
        else: body

    body =
      if max_tokens = Keyword.get(options, :max_tokens),
        do: Map.put(body, :max_tokens, max_tokens),
        else: body

    body
  end

  defp format_messages(messages) do
    Enum.map(messages, fn msg ->
      base = %{role: msg[:role] || msg["role"]}

      base =
        if content = msg[:content] || msg["content"],
          do: Map.put(base, :content, content),
          else: base

      base =
        if tool_calls = msg[:tool_calls] || msg["tool_calls"],
          do: Map.put(base, :tool_calls, tool_calls),
          else: base

      base =
        if tool_call_id = msg[:tool_call_id] || msg["tool_call_id"],
          do: Map.put(base, :tool_call_id, tool_call_id),
          else: base

      base
    end)
  end

  defp build_headers(nil), do: [{"content-type", "application/json"}]

  defp build_headers(api_key) do
    [
      {"content-type", "application/json"},
      {"authorization", "Bearer #{api_key}"}
    ]
  end

  defp parse_response(%{"choices" => [choice | _], "model" => model, "usage" => usage}) do
    message = choice["message"]

    {:ok,
     %{
       content: message["content"],
       tool_calls: message["tool_calls"] || [],
       model: model,
       usage: %{
         prompt_tokens: usage["prompt_tokens"],
         completion_tokens: usage["completion_tokens"],
         total_tokens: usage["total_tokens"]
       }
     }}
  end

  defp parse_response(response) do
    {:error, {:invalid_response, response}}
  end

  @doc """
  Sends a streaming chat request to an OpenAI-compatible API.

  The callback receives:
    - {:token, text} - Content tokens as they arrive
    - {:tool_call, call} - Tool call when detected
    - {:done, response} - Final response
    - {:error, reason} - Error occurred

  ## Example

      OpenAICompatible.stream_chat(config, messages, [], fn
        {:token, text} -> IO.write(text)
        {:done, _response} -> IO.puts("")
        _ -> :ok
      end)
  """
  def stream_chat(config, messages, options \\ [], callback) do
    alias Agentic.LLM.Streaming

    base_url = config[:base_url] || config["base_url"] || @default_base_url
    api_key = config[:api_key] || config["api_key"]
    model = config[:model] || config["model"]

    url = "#{base_url}/chat/completions"

    body =
      build_request_body(model, messages, options)
      |> Map.put(:stream, true)

    headers = build_headers(api_key)

    Streaming.stream_request(url, body, headers,
      on_event: callback,
      format: :openai
    )
  end
end
