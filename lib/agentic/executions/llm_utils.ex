defmodule Agentic.Executions.LLMUtils do
  @moduledoc """
  Shared utilities for AI node processors.

  Provides retry logic, JSON response cleaning, and confidence normalization
  for AI Classify and AI Extract nodes.
  """

  @max_retries 3
  @initial_delay_ms 1000

  @doc """
  Wraps an LLM call function with exponential backoff retry logic.

  ## Options
    * `:max_retries` - Maximum number of retry attempts (default: 3)
    * `:initial_delay` - Initial delay in milliseconds (default: 1000)

  ## Error handling
    * 429 (rate limit): exponential backoff with jitter, retry
    * 5xx errors: exponential backoff with jitter, retry
    * Parse errors: retry once with same delay
    * Other errors: return immediately without retry

  ## Examples

      iex> LLMUtils.call_with_retry(fn -> {:ok, "response"} end)
      {:ok, "response"}

      iex> LLMUtils.call_with_retry(fn -> {:error, :some_error} end)
      {:error, :some_error}
  """
  def call_with_retry(fun, opts \\ []) do
    max_retries = Keyword.get(opts, :max_retries, @max_retries)
    initial_delay = Keyword.get(opts, :initial_delay, @initial_delay_ms)

    do_retry(fun, 0, max_retries, initial_delay)
  end

  @doc """
  Cleans LLM response text for JSON parsing.

  Strips markdown code fences (```json ... ``` or ``` ... ```) and trims whitespace.

  ## Examples

      iex> LLMUtils.clean_json_response("```json\\n{\\"a\\":1}\\n```")
      "{\\"a\\":1}"

      iex> LLMUtils.clean_json_response("```\\n{\\"b\\":2}\\n```")
      "{\\"b\\":2}"

      iex> LLMUtils.clean_json_response("  {\\"c\\":3}  ")
      "{\\"c\\":3}"
  """
  def clean_json_response(response) when is_binary(response) do
    response
    |> String.trim()
    |> strip_code_fences()
    |> String.trim()
  end

  def clean_json_response(_), do: ""

  @doc """
  Normalizes a confidence value to the 0.0-1.0 range.

  ## Examples

      iex> LLMUtils.clamp_confidence(1.5)
      1.0

      iex> LLMUtils.clamp_confidence(-0.5)
      0.0

      iex> LLMUtils.clamp_confidence(0.75)
      0.75
  """
  def clamp_confidence(value) when is_number(value) do
    value
    |> max(0.0)
    |> min(1.0)
    |> ensure_float()
  end

  def clamp_confidence(_), do: 0.0

  @doc """
  Parses JSON from an LLM response, cleaning markdown code fences first.

  ## Examples

      iex> LLMUtils.parse_json_response("```json\\n{\\"a\\":1}\\n```")
      {:ok, %{"a" => 1}}

      iex> LLMUtils.parse_json_response("invalid json")
      {:error, :invalid_json}
  """
  def parse_json_response(response) do
    response
    |> clean_json_response()
    |> Jason.decode()
    |> case do
      {:ok, decoded} -> {:ok, decoded}
      {:error, _} -> {:error, :invalid_json}
    end
  end

  # Private helpers

  defp do_retry(fun, attempt, max_retries, delay) do
    case fun.() do
      {:ok, result} ->
        {:ok, result}

      {:error, reason} = error ->
        if attempt < max_retries and should_retry?(reason) do
          actual_delay = calculate_delay(delay, reason)
          Process.sleep(actual_delay)
          next_delay = if parse_error?(reason), do: delay, else: delay * 2
          do_retry(fun, attempt + 1, max_retries, next_delay)
        else
          error
        end
    end
  end

  defp should_retry?(reason) do
    rate_limit_error?(reason) or server_error?(reason) or parse_error?(reason)
  end

  defp rate_limit_error?({:rate_limit, _}), do: true
  defp rate_limit_error?({:http_error, 429}), do: true
  defp rate_limit_error?({:http_error, 429, _}), do: true
  defp rate_limit_error?(:rate_limit), do: true
  defp rate_limit_error?(_), do: false

  defp server_error?({:http_error, status}) when status >= 500 and status < 600, do: true
  defp server_error?({:http_error, status, _}) when status >= 500 and status < 600, do: true
  defp server_error?({:server_error, _}), do: true
  defp server_error?(:server_error), do: true
  defp server_error?(_), do: false

  defp parse_error?(:invalid_json), do: true
  defp parse_error?({:parse_error, _}), do: true
  defp parse_error?({:invalid_json, _}), do: true
  defp parse_error?(_), do: false

  defp calculate_delay(base_delay, reason) do
    # Add jitter: random value between 0 and 50% of base delay
    jitter = :rand.uniform(div(base_delay, 2) + 1) - 1

    # For parse errors, use base delay without exponential increase
    if parse_error?(reason) do
      base_delay + jitter
    else
      base_delay + jitter
    end
  end

  defp strip_code_fences(text) do
    # Match ```json ... ``` or ``` ... ```
    cond do
      String.starts_with?(text, "```json") ->
        text
        |> String.replace_prefix("```json", "")
        |> String.trim_leading("\n")
        |> String.replace_suffix("```", "")
        |> String.trim_trailing("\n")

      String.starts_with?(text, "```") ->
        text
        |> String.replace_prefix("```", "")
        |> String.trim_leading("\n")
        |> String.replace_suffix("```", "")
        |> String.trim_trailing("\n")

      true ->
        text
    end
  end

  defp ensure_float(value) when is_float(value), do: value
  defp ensure_float(value) when is_integer(value), do: value * 1.0
end
