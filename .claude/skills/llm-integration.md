# Skill: LLM Integration

## When to Use
When the user asks to integrate with AI/LLM providers, create agent chat functionality, or implement tool calling.

## Instructions

### 1. Create LLM Behaviour

Location: `lib/agentic/llm/behaviour.ex`

```elixir
defmodule Agentic.LLM.Behaviour do
  @moduledoc """
  Behaviour that all LLM provider adapters must implement.
  """

  @type message :: %{role: String.t(), content: String.t()}
  @type tool :: %{name: String.t(), description: String.t(), parameters: map()}
  @type response :: %{
    content: String.t() | nil,
    tool_calls: list(map()),
    finish_reason: String.t(),
    usage: %{prompt_tokens: integer(), completion_tokens: integer()}
  }

  @callback chat(messages :: list(message()), opts :: keyword()) ::
    {:ok, response()} | {:error, term()}

  @callback stream_chat(messages :: list(message()), opts :: keyword()) ::
    Enumerable.t()
end
```

### 2. Create OpenAI-Compatible Adapter (Works for OpenAI + LM Studio)

Location: `lib/agentic/llm/openai_compatible.ex`

This single adapter works for:
- **OpenAI**: `https://api.openai.com/v1`
- **LM Studio**: `http://localhost:1234/v1` (local, no API key needed)
- **Other compatible APIs**: Any OpenAI-compatible endpoint

```elixir
defmodule Agentic.LLM.OpenAICompatible do
  @moduledoc """
  OpenAI-compatible API adapter. Works with OpenAI, LM Studio, and other compatible APIs.
  """

  @behaviour Agentic.LLM.Behaviour

  @default_base_url "https://api.openai.com/v1"

  @impl true
  def chat(messages, opts) do
    base_url = Keyword.get(opts, :base_url, @default_base_url)
    api_key = Keyword.get(opts, :api_key)  # Optional for local LM Studio
    model = Keyword.get(opts, :model, "gpt-4")
    tools = Keyword.get(opts, :tools, [])

    body =
      %{
        model: model,
        messages: format_messages(messages),
        temperature: Keyword.get(opts, :temperature, 0.7),
        max_tokens: Keyword.get(opts, :max_tokens)
      }
      |> maybe_add_tools(tools)
      |> reject_nil_values()

    case Req.post("#{@base_url}/chat/completions",
           json: body,
           auth: {:bearer, api_key},
           receive_timeout: 120_000
         ) do
      {:ok, %{status: 200, body: body}} ->
        {:ok, parse_response(body)}

      {:ok, %{status: status, body: body}} ->
        {:error, {:api_error, status, body}}

      {:error, reason} ->
        {:error, {:request_error, reason}}
    end
  end

  @impl true
  def stream_chat(messages, opts) do
    api_key = Keyword.fetch!(opts, :api_key)
    model = Keyword.get(opts, :model, "gpt-4")

    body = %{
      model: model,
      messages: format_messages(messages),
      stream: true,
      temperature: Keyword.get(opts, :temperature, 0.7)
    }

    Stream.resource(
      fn -> start_stream(body, api_key) end,
      &next_chunk/1,
      &close_stream/1
    )
  end

  defp format_messages(messages) do
    Enum.map(messages, fn
      %{role: role, content: content} when is_binary(content) ->
        %{role: to_string(role), content: content}

      %{role: role, content: content, tool_calls: tool_calls} ->
        %{role: to_string(role), content: content, tool_calls: tool_calls}

      %{role: :tool, content: content, tool_call_id: id} ->
        %{role: "tool", content: content, tool_call_id: id}
    end)
  end

  defp maybe_add_tools(body, []), do: body
  defp maybe_add_tools(body, tools) do
    formatted_tools = Enum.map(tools, fn tool ->
      %{
        type: "function",
        function: %{
          name: tool.name,
          description: tool.description,
          parameters: tool.schema
        }
      }
    end)

    Map.put(body, :tools, formatted_tools)
  end

  defp parse_response(%{"choices" => [choice | _], "usage" => usage}) do
    message = choice["message"]

    %{
      content: message["content"],
      tool_calls: message["tool_calls"] || [],
      finish_reason: choice["finish_reason"],
      usage: %{
        prompt_tokens: usage["prompt_tokens"],
        completion_tokens: usage["completion_tokens"]
      }
    }
  end

  defp reject_nil_values(map) do
    map
    |> Enum.reject(fn {_, v} -> is_nil(v) end)
    |> Map.new()
  end
end
```

### 3. Create Anthropic Adapter

Location: `lib/agentic/llm/anthropic.ex`

```elixir
defmodule Agentic.LLM.Anthropic do
  @moduledoc """
  Anthropic Claude API adapter.
  """

  @behaviour Agentic.LLM.Behaviour

  @base_url "https://api.anthropic.com/v1"
  @api_version "2023-06-01"

  @impl true
  def chat(messages, opts) do
    api_key = Keyword.fetch!(opts, :api_key)
    model = Keyword.get(opts, :model, "claude-sonnet-4-20250514")
    tools = Keyword.get(opts, :tools, [])

    {system_message, other_messages} = extract_system_message(messages)

    body =
      %{
        model: model,
        messages: format_messages(other_messages),
        system: system_message,
        max_tokens: Keyword.get(opts, :max_tokens, 4096),
        temperature: Keyword.get(opts, :temperature, 0.7)
      }
      |> maybe_add_tools(tools)
      |> reject_nil_values()

    headers = [
      {"x-api-key", api_key},
      {"anthropic-version", @api_version}
    ]

    case Req.post("#{@base_url}/messages",
           json: body,
           headers: headers,
           receive_timeout: 120_000
         ) do
      {:ok, %{status: 200, body: body}} ->
        {:ok, parse_response(body)}

      {:ok, %{status: status, body: body}} ->
        {:error, {:api_error, status, body}}

      {:error, reason} ->
        {:error, {:request_error, reason}}
    end
  end

  defp extract_system_message(messages) do
    case Enum.split_with(messages, fn m -> m.role == :system end) do
      {[%{content: system} | _], others} -> {system, others}
      {[], others} -> {nil, others}
    end
  end

  defp format_messages(messages) do
    Enum.map(messages, fn
      %{role: :user, content: content} -> %{role: "user", content: content}
      %{role: :assistant, content: content} -> %{role: "assistant", content: content}
    end)
  end

  defp parse_response(%{"content" => content, "usage" => usage, "stop_reason" => stop_reason}) do
    text_content = content
    |> Enum.find(fn c -> c["type"] == "text" end)
    |> then(fn c -> c && c["text"] end)

    tool_use = content
    |> Enum.filter(fn c -> c["type"] == "tool_use" end)
    |> Enum.map(fn c ->
      %{
        "id" => c["id"],
        "type" => "function",
        "function" => %{
          "name" => c["name"],
          "arguments" => Jason.encode!(c["input"])
        }
      }
    end)

    %{
      content: text_content,
      tool_calls: tool_use,
      finish_reason: stop_reason,
      usage: %{
        prompt_tokens: usage["input_tokens"],
        completion_tokens: usage["output_tokens"]
      }
    }
  end
end
```

### 4. Create Unified Client

Location: `lib/agentic/llm/client.ex`

```elixir
defmodule Agentic.LLM.Client do
  @moduledoc """
  Unified LLM client that routes to the appropriate provider.
  """

  alias Agentic.LLM.{OpenAI, Anthropic}

  def chat(agent, messages, opts \\ []) do
    provider = get_provider_module(agent.model_provider)

    opts =
      opts
      |> Keyword.put(:model, agent.model_name)
      |> Keyword.put(:temperature, agent.temperature)
      |> Keyword.put(:max_tokens, agent.max_tokens)
      |> Keyword.put(:api_key, get_api_key(agent))

    provider.chat(messages, opts)
  end

  defp get_provider_module(:openai), do: OpenAI
  defp get_provider_module(:anthropic), do: Anthropic

  defp get_api_key(agent) do
    # Fetch from encrypted credentials storage
    Agentic.Credentials.get_api_key(agent.organization_id, agent.model_provider)
  end
end
```

### 5. Tool Execution

```elixir
defmodule Agentic.LLM.ToolExecutor do
  @moduledoc """
  Executes tool calls from LLM responses.
  """

  def execute_tool_calls(agent, tool_calls) do
    Enum.map(tool_calls, fn tool_call ->
      tool = find_tool(agent, tool_call["function"]["name"])
      args = Jason.decode!(tool_call["function"]["arguments"])

      result = execute_tool(tool, args)

      %{
        role: :tool,
        content: Jason.encode!(result),
        tool_call_id: tool_call["id"]
      }
    end)
  end

  defp find_tool(agent, name) do
    Enum.find(agent.tools, fn t -> t.name == name end)
  end

  defp execute_tool(%{type: :function, config: config}, args) do
    # Execute custom function
    apply(String.to_existing_atom(config["module"]), String.to_existing_atom(config["function"]), [args])
  end

  defp execute_tool(%{type: :api, config: config}, args) do
    # Make HTTP request
    url = render_template(config["url"], args)
    Req.post!(url, json: args).body
  end
end
```

## Key Conventions

1. **Always handle errors** - API calls can fail
2. **Set appropriate timeouts** - LLM calls can be slow
3. **Store API keys securely** - Use encrypted credentials
4. **Format messages consistently** - Each provider has different formats
5. **Parse tool calls** - Handle function calling responses
6. **Track token usage** - For billing and limits
