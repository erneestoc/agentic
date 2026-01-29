defmodule Agentic.LLM.Anthropic do
  @moduledoc """
  Adapter for Anthropic's Claude API.
  """

  @behaviour Agentic.LLM.Behaviour

  require Logger

  @default_base_url "https://api.anthropic.com/v1"
  @api_version "2023-06-01"

  @impl true
  def chat(config, messages, options \\ []) do
    api_key = config[:api_key] || config["api_key"]
    model = config[:model] || config["model"]
    base_url = config[:base_url] || config["base_url"] || @default_base_url

    url = "#{base_url}/messages"

    {system_messages, conversation_messages} = split_system_messages(messages)

    body = build_request_body(model, system_messages, conversation_messages, options)

    headers = build_headers(api_key)

    case Req.post(url, json: body, headers: headers, receive_timeout: 120_000) do
      {:ok, %{status: 200, body: response_body}} ->
        parse_response(response_body)

      {:ok, %{status: status, body: body}} ->
        Logger.error("Anthropic API error: status=#{status} body=#{inspect(body)}")
        {:error, {:api_error, status, body}}

      {:error, reason} ->
        Logger.error("Anthropic API request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  defp split_system_messages(messages) do
    Enum.split_with(messages, fn msg ->
      (msg[:role] || msg["role"]) == "system"
    end)
  end

  defp build_request_body(model, system_messages, conversation_messages, options) do
    body = %{
      model: model,
      messages: format_messages(conversation_messages),
      max_tokens: Keyword.get(options, :max_tokens, 4096)
    }

    body =
      if Enum.any?(system_messages) do
        system_content =
          system_messages
          |> Enum.map(fn msg -> msg[:content] || msg["content"] end)
          |> Enum.join("\n\n")

        Map.put(body, :system, system_content)
      else
        body
      end

    body =
      if tools = Keyword.get(options, :tools) do
        Map.put(body, :tools, format_tools(tools))
      else
        body
      end

    body =
      if temp = Keyword.get(options, :temperature),
        do: Map.put(body, :temperature, temp),
        else: body

    body
  end

  defp format_messages(messages) do
    Enum.map(messages, fn msg ->
      role = msg[:role] || msg["role"]

      case role do
        "tool" ->
          # Anthropic uses tool_result content block
          tool_results = msg[:tool_results] || msg["tool_results"] || []

          %{
            role: "user",
            content:
              Enum.map(tool_results, fn result ->
                %{
                  type: "tool_result",
                  tool_use_id: result["tool_call_id"] || result[:tool_call_id],
                  content: Jason.encode!(result["result"] || result[:result])
                }
              end)
          }

        "assistant" ->
          tool_calls = msg[:tool_calls] || msg["tool_calls"] || []

          content =
            if content = msg[:content] || msg["content"] do
              [%{type: "text", text: content}]
            else
              []
            end

          tool_use_content =
            Enum.map(tool_calls, fn tc ->
              %{
                type: "tool_use",
                id: tc["id"] || tc[:id],
                name: tc["function"]["name"],
                input: Jason.decode!(tc["function"]["arguments"])
              }
            end)

          %{
            role: "assistant",
            content: content ++ tool_use_content
          }

        _ ->
          %{
            role: role,
            content: msg[:content] || msg["content"]
          }
      end
    end)
  end

  defp format_tools(tools) do
    Enum.map(tools, fn tool ->
      function = tool[:function] || tool["function"]

      %{
        name: function[:name] || function["name"],
        description: function[:description] || function["description"],
        input_schema: function[:parameters] || function["parameters"]
      }
    end)
  end

  defp build_headers(api_key) do
    [
      {"content-type", "application/json"},
      {"x-api-key", api_key},
      {"anthropic-version", @api_version}
    ]
  end

  defp parse_response(%{"content" => content, "model" => model, "usage" => usage}) do
    {text_content, tool_calls} = extract_content(content)

    {:ok,
     %{
       content: text_content,
       tool_calls: tool_calls,
       model: model,
       usage: %{
         prompt_tokens: usage["input_tokens"],
         completion_tokens: usage["output_tokens"],
         total_tokens: usage["input_tokens"] + usage["output_tokens"]
       }
     }}
  end

  defp parse_response(response) do
    {:error, {:invalid_response, response}}
  end

  defp extract_content(content_blocks) do
    text_content =
      content_blocks
      |> Enum.filter(fn block -> block["type"] == "text" end)
      |> Enum.map(fn block -> block["text"] end)
      |> Enum.join("\n")
      |> case do
        "" -> nil
        text -> text
      end

    tool_calls =
      content_blocks
      |> Enum.filter(fn block -> block["type"] == "tool_use" end)
      |> Enum.map(fn block ->
        %{
          "id" => block["id"],
          "type" => "function",
          "function" => %{
            "name" => block["name"],
            "arguments" => Jason.encode!(block["input"])
          }
        }
      end)

    {text_content, tool_calls}
  end

  @doc """
  Sends a streaming chat request to the Anthropic API.

  The callback receives:
    - {:token, text} - Content tokens as they arrive
    - {:tool_call, call} - Tool call when detected
    - {:done, response} - Final response
    - {:error, reason} - Error occurred

  ## Example

      Anthropic.stream_chat(config, messages, [], fn
        {:token, text} -> IO.write(text)
        {:done, _response} -> IO.puts("")
        _ -> :ok
      end)
  """
  def stream_chat(config, messages, options \\ [], callback) do
    alias Agentic.LLM.Streaming

    api_key = config[:api_key] || config["api_key"]
    model = config[:model] || config["model"]
    base_url = config[:base_url] || config["base_url"] || @default_base_url

    url = "#{base_url}/messages"

    {system_messages, conversation_messages} = split_system_messages(messages)

    body =
      build_request_body(model, system_messages, conversation_messages, options)
      |> Map.put(:stream, true)

    headers = build_headers(api_key)

    Streaming.stream_request(url, body, headers,
      on_event: callback,
      format: :anthropic
    )
  end
end
