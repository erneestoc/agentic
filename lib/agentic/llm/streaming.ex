defmodule Agentic.LLM.Streaming do
  @moduledoc """
  Streaming support for LLM responses.

  Provides helpers for parsing Server-Sent Events (SSE) from LLM APIs
  and streaming tokens to callbacks.

  ## Usage

  Callbacks receive events in this format:
  - {:token, text} - A content token
  - {:tool_call, tool_call} - Tool call request (for agents)
  - {:done, response} - Streaming complete with final response
  - {:error, reason} - Error occurred

  ## Example

      Streaming.stream_request(url, body, headers, fn
        {:token, text} -> send(self(), {:stream_token, text})
        {:done, response} -> send(self(), {:stream_done, response})
        {:error, reason} -> send(self(), {:stream_error, reason})
      end)
  """

  require Logger

  @doc """
  Makes a streaming HTTP request and parses SSE events.

  Options:
    - :on_event - Callback function receiving stream events
    - :format - :openai or :anthropic (default: :openai)
  """
  def stream_request(url, body, headers, opts \\ []) do
    callback = Keyword.fetch!(opts, :on_event)
    format = Keyword.get(opts, :format, :openai)

    # State for accumulating partial SSE data and final response
    initial_state = %{
      buffer: "",
      content: "",
      tool_calls: [],
      finish_reason: nil,
      usage: nil
    }

    # Store initial state
    Process.put(:stream_state, initial_state)

    # Use Req with streaming into callback
    result =
      Req.post(url,
        json: body,
        headers: headers,
        receive_timeout: 120_000,
        into: fn {:data, chunk}, {req, resp} ->
          # Get current state
          state = Process.get(:stream_state, initial_state)
          # Accumulate and parse SSE chunks
          new_state = parse_sse_chunk(chunk, state, callback, format)
          # Update state in process dictionary for next chunk
          Process.put(:stream_state, new_state)
          {:cont, {req, resp}}
        end
      )

    # Get final state
    final_state = Process.get(:stream_state, initial_state)
    Process.delete(:stream_state)

    case result do
      {:ok, %{status: 200}} ->
        response = build_final_response(final_state)
        callback.({:done, response})
        {:ok, response}

      {:ok, %{status: status, body: body}} ->
        error = {:api_error, status, body}
        callback.({:error, error})
        {:error, error}

      {:error, reason} ->
        callback.({:error, reason})
        {:error, reason}
    end
  end

  @doc """
  Simplified streaming that collects all tokens and returns final response.
  Useful when you want streaming UI but still need the complete response.
  """
  def stream_and_collect(url, body, headers, token_callback, opts \\ []) do
    format = Keyword.get(opts, :format, :openai)

    stream_request(url, body, headers,
      on_event: fn
        {:token, text} -> token_callback.(text)
        {:tool_call, _} = event -> token_callback.(event)
        {:done, _} -> :ok
        {:error, _} -> :ok
      end,
      format: format
    )
  end

  @doc """
  Parses an SSE chunk and emits events via callback.

  This function is public for testing purposes.
  """
  def parse_sse_chunk(chunk, state, callback, format) do
    # Append to buffer and split by double newlines (SSE event separator)
    buffer = state.buffer <> chunk
    {events, remaining} = split_sse_events(buffer)

    # Process each complete event
    new_state =
      Enum.reduce(events, %{state | buffer: ""}, fn event, acc ->
        parse_sse_event(event, acc, callback, format)
      end)

    %{new_state | buffer: remaining}
  end

  defp split_sse_events(buffer) do
    # SSE events are separated by double newlines
    parts = String.split(buffer, ~r/\n\n/, parts: :infinity)

    case parts do
      [] -> {[], buffer}
      [incomplete] -> {[], incomplete}
      parts ->
        {complete, [remaining]} = Enum.split(parts, -1)
        {complete, remaining}
    end
  end

  defp parse_sse_event(event, state, callback, :openai) do
    # Parse SSE data line
    case extract_data_line(event) do
      nil -> state
      "[DONE]" -> state
      data ->
        case Jason.decode(data) do
          {:ok, parsed} -> handle_openai_event(parsed, state, callback)
          {:error, _} -> state
        end
    end
  end

  defp parse_sse_event(event, state, callback, :anthropic) do
    case extract_data_line(event) do
      nil -> state
      data ->
        case Jason.decode(data) do
          {:ok, parsed} -> handle_anthropic_event(parsed, state, callback)
          {:error, _} -> state
        end
    end
  end

  defp extract_data_line(event) do
    event
    |> String.split("\n")
    |> Enum.find_value(fn line ->
      case String.split(line, "data: ", parts: 2) do
        [_, data] -> String.trim(data)
        _ -> nil
      end
    end)
  end

  # OpenAI streaming format
  defp handle_openai_event(%{"choices" => [choice | _]} = event, state, callback) do
    delta = choice["delta"] || %{}

    # Handle content delta
    state =
      case delta["content"] do
        nil -> state
        "" -> state
        text ->
          callback.({:token, text})
          %{state | content: state.content <> text}
      end

    # Handle tool call deltas
    state =
      case delta["tool_calls"] do
        nil -> state
        tool_calls -> accumulate_tool_calls(state, tool_calls, callback)
      end

    # Handle finish reason
    state =
      case choice["finish_reason"] do
        nil -> state
        reason -> %{state | finish_reason: reason}
      end

    # Handle usage (final event often includes this)
    case event["usage"] do
      nil -> state
      usage -> %{state | usage: usage}
    end
  end

  defp handle_openai_event(_event, state, _callback), do: state

  # Anthropic streaming format
  defp handle_anthropic_event(%{"type" => "content_block_delta", "delta" => delta}, state, callback) do
    case delta do
      %{"type" => "text_delta", "text" => text} ->
        callback.({:token, text})
        %{state | content: state.content <> text}

      %{"type" => "input_json_delta", "partial_json" => _json} ->
        # Tool input streaming - accumulate
        state

      _ ->
        state
    end
  end

  defp handle_anthropic_event(%{"type" => "message_delta", "delta" => delta, "usage" => usage}, state, _callback) do
    state
    |> Map.put(:finish_reason, delta["stop_reason"])
    |> Map.put(:usage, usage)
  end

  defp handle_anthropic_event(%{"type" => "message_start", "message" => msg}, state, _callback) do
    %{state | usage: msg["usage"]}
  end

  defp handle_anthropic_event(_event, state, _callback), do: state

  defp accumulate_tool_calls(state, tool_call_deltas, callback) do
    Enum.reduce(tool_call_deltas, state, fn delta, acc ->
      index = delta["index"] || 0
      existing = Enum.at(acc.tool_calls, index, %{id: nil, name: nil, arguments: ""})

      updated =
        existing
        |> Map.put(:id, delta["id"] || existing.id)
        |> Map.put(:name, get_in(delta, ["function", "name"]) || existing.name)
        |> Map.update!(:arguments, fn args ->
          args <> (get_in(delta, ["function", "arguments"]) || "")
        end)

      # Emit tool call when complete (has name and arguments with closing brace)
      if updated.name && String.contains?(updated.arguments || "", "}") do
        callback.({:tool_call, updated})
      end

      tool_calls = List.replace_at(acc.tool_calls ++ [nil], index, updated)
      %{acc | tool_calls: Enum.reject(tool_calls, &is_nil/1)}
    end)
  end

  defp build_final_response(state) do
    %{
      content: state.content,
      tool_calls: if(state.tool_calls == [], do: nil, else: state.tool_calls),
      finish_reason: state.finish_reason,
      usage: format_usage(state.usage)
    }
  end

  defp format_usage(nil), do: %{input_tokens: 0, output_tokens: 0}
  defp format_usage(%{"prompt_tokens" => input, "completion_tokens" => output}) do
    %{input_tokens: input, output_tokens: output}
  end
  defp format_usage(%{"input_tokens" => input, "output_tokens" => output}) do
    %{input_tokens: input, output_tokens: output}
  end
  defp format_usage(usage), do: usage
end
