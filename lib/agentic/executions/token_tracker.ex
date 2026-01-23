defmodule Agentic.Executions.TokenTracker do
  @moduledoc """
  Tracks token usage and costs across agent loop iterations.

  Provides accumulation of input/output tokens and enforcement of
  configurable cost caps to prevent runaway execution costs.

  ## Usage

      tracker = TokenTracker.new()

      # After each LLM call
      tracker =
        tracker
        |> TokenTracker.add(response)
        |> TokenTracker.increment_iteration()

      # Check limits before next iteration
      if TokenTracker.exceeds_cap?(tracker, 10_000) do
        {:error, :token_cap_exceeded}
      end
  """

  defstruct [
    :input_tokens,
    :output_tokens,
    :total_tokens,
    :iterations,
    :started_at
  ]

  @type t :: %__MODULE__{
          input_tokens: non_neg_integer(),
          output_tokens: non_neg_integer(),
          total_tokens: non_neg_integer(),
          iterations: non_neg_integer(),
          started_at: DateTime.t()
        }

  @doc """
  Creates a new token tracker.

  ## Examples

      iex> tracker = TokenTracker.new()
      iex> tracker.total_tokens
      0
  """
  def new do
    %__MODULE__{
      input_tokens: 0,
      output_tokens: 0,
      total_tokens: 0,
      iterations: 0,
      started_at: DateTime.utc_now()
    }
  end

  @doc """
  Adds usage from an LLM response to the tracker.

  Accepts usage in various formats:
  - Map with :usage key containing token counts
  - Map with direct token counts (prompt_tokens, completion_tokens, total_tokens)
  - String keys or atom keys

  ## Examples

      # From a typical LLM response
      tracker = TokenTracker.add(tracker, %{usage: %{prompt_tokens: 100, completion_tokens: 50}})

      # Direct usage map
      tracker = TokenTracker.add(tracker, %{prompt_tokens: 100, completion_tokens: 50})
  """
  def add(%__MODULE__{} = tracker, %{usage: usage}) do
    add_usage(tracker, usage)
  end

  def add(%__MODULE__{} = tracker, usage) when is_map(usage) do
    add_usage(tracker, usage)
  end

  defp add_usage(%__MODULE__{} = tracker, usage) do
    prompt = usage[:prompt_tokens] || usage["prompt_tokens"] || 0
    completion = usage[:completion_tokens] || usage["completion_tokens"] || 0
    total = usage[:total_tokens] || usage["total_tokens"] || prompt + completion

    %{
      tracker
      | input_tokens: tracker.input_tokens + prompt,
        output_tokens: tracker.output_tokens + completion,
        total_tokens: tracker.total_tokens + total
    }
  end

  @doc """
  Increments the iteration counter.

  Call this after each agent loop iteration to track loop count.

  ## Examples

      iex> tracker = TokenTracker.new()
      iex> tracker = TokenTracker.increment_iteration(tracker)
      iex> tracker.iterations
      1
  """
  def increment_iteration(%__MODULE__{} = tracker) do
    %__MODULE__{tracker | iterations: tracker.iterations + 1}
  end

  @doc """
  Checks if total tokens exceed the cost cap.

  Returns true if cap is exceeded or would likely be exceeded by the next response.
  Uses a 10% buffer (triggers at 90% of cap) to avoid going over.

  ## Parameters
    - tracker: The token tracker struct
    - cap: Maximum allowed tokens, or nil for no cap

  ## Examples

      iex> tracker = TokenTracker.new() |> TokenTracker.add(%{total_tokens: 900})
      iex> TokenTracker.exceeds_cap?(tracker, 1000)
      true  # 900 >= 1000 * 0.9

      iex> tracker = TokenTracker.new() |> TokenTracker.add(%{total_tokens: 500})
      iex> TokenTracker.exceeds_cap?(tracker, 1000)
      false  # 500 < 900
  """
  def exceeds_cap?(%__MODULE__{total_tokens: total}, cap) when is_number(cap) and cap > 0 do
    # Add 10% buffer to account for response tokens not yet counted
    total >= cap * 0.9
  end

  def exceeds_cap?(_, nil), do: false
  def exceeds_cap?(_, _), do: false

  @doc """
  Checks if iteration limit is reached.

  ## Parameters
    - tracker: The token tracker struct
    - max: Maximum allowed iterations, or nil for no limit

  ## Examples

      iex> tracker = TokenTracker.new() |> TokenTracker.increment_iteration()
      iex> TokenTracker.exceeds_iterations?(tracker, 1)
      true

      iex> TokenTracker.exceeds_iterations?(tracker, nil)
      false
  """
  def exceeds_iterations?(%__MODULE__{iterations: iterations}, max) when is_integer(max) do
    iterations >= max
  end

  def exceeds_iterations?(_, nil), do: false

  @doc """
  Returns a summary map of tracking state.

  Useful for logging, debugging, or storing execution metadata.

  ## Examples

      iex> tracker = TokenTracker.new()
      iex> summary = TokenTracker.summary(tracker)
      %{input_tokens: 0, output_tokens: 0, total_tokens: 0, iterations: 0, duration_ms: ...}
  """
  def summary(%__MODULE__{} = tracker) do
    %{
      input_tokens: tracker.input_tokens,
      output_tokens: tracker.output_tokens,
      total_tokens: tracker.total_tokens,
      iterations: tracker.iterations,
      duration_ms: DateTime.diff(DateTime.utc_now(), tracker.started_at, :millisecond)
    }
  end

  @doc """
  Estimates cost based on token counts and pricing.

  Default pricing is approximate for Claude/GPT-4 class models.
  Pricing is per 1 million tokens.

  ## Options
    - :input_price_per_million - Price per 1M input tokens (default: 3.0)
    - :output_price_per_million - Price per 1M output tokens (default: 15.0)

  ## Examples

      iex> tracker = TokenTracker.new() |> TokenTracker.add(%{prompt_tokens: 1000, completion_tokens: 500})
      iex> TokenTracker.estimate_cost(tracker)
      0.0105  # (1000/1M * 3.0) + (500/1M * 15.0)

      # Custom pricing for different models
      iex> TokenTracker.estimate_cost(tracker, input_price_per_million: 0.5, output_price_per_million: 1.5)
      0.00125
  """
  def estimate_cost(%__MODULE__{} = tracker, opts \\ []) do
    input_price = Keyword.get(opts, :input_price_per_million, 3.0)
    output_price = Keyword.get(opts, :output_price_per_million, 15.0)

    input_cost = tracker.input_tokens / 1_000_000 * input_price
    output_cost = tracker.output_tokens / 1_000_000 * output_price

    Float.round(input_cost + output_cost, 6)
  end
end
