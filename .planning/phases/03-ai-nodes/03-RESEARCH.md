# Phase 3: AI Nodes - Research

**Researched:** 2026-01-23
**Domain:** LLM-based text classification and structured data extraction
**Confidence:** HIGH

## Summary

Phase 3 implements two AI-powered node processors: AI Classify (categorizes text into user-defined categories) and AI Extract (extracts structured data from unstructured text). Both leverage the existing LLM infrastructure (OpenAI-compatible and Anthropic adapters) and credential system already in place.

The implementation follows established patterns from the existing `AIPrompt` node processor, with the key difference being structured output handling. For classification, the LLM returns confidence-scored category assignments. For extraction, the LLM returns JSON matching a user-provided schema with type coercion and null handling for missing fields.

**Primary recommendation:** Use prompt engineering with JSON mode for structured outputs, implement retry logic with exponential backoff for reliability, and add the `ex_json_schema` library for schema validation.

## Standard Stack

The established libraries/tools for this domain:

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Req | ~> 0.5 | HTTP client | Already in project, used by LLM adapters |
| Jason | ~> 1.2 | JSON parsing | Already in project, standard Elixir JSON |
| ex_json_schema | ~> 0.11.1 | JSON Schema validation | Standard Elixir lib for JSON Schema draft 4/6/7 |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| (built-in) | - | :crypto for backoff jitter | Randomizing retry delays |
| (built-in) | - | Process.sleep/1 | Implementing backoff delays |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| ex_json_schema | JSV | JSV supports draft/2020-12 but ex_json_schema is more mature and widely used |
| Prompt-based JSON | OpenAI Structured Outputs | Structured Outputs guarantees schema conformance but requires specific API parameters |

**Installation:**
```bash
# Add to mix.exs deps
{:ex_json_schema, "~> 0.11"}
```

## Architecture Patterns

### Recommended Project Structure
```
lib/agentic/executions/node_processors/
├── ai_classify.ex       # AI Classify processor
├── ai_extract.ex        # AI Extract processor
└── llm_utils.ex         # Shared LLM utilities (retry, prompt building)
```

### Pattern 1: Structured Output via Prompt Engineering
**What:** Request JSON output in system prompt, parse and validate response
**When to use:** Default approach for both OpenAI-compatible and Anthropic providers
**Example:**
```elixir
# Source: Existing AIPrompt pattern + research findings
defp build_classify_messages(text, categories, multi_label) do
  categories_json = Jason.encode!(categories)

  system_prompt = """
  You are a text classifier. Classify the given text into one or more of the provided categories.

  Categories: #{categories_json}

  Respond with ONLY valid JSON in this exact format:
  #{if multi_label do
    ~s({"classifications": [{"category": "category_name", "confidence": 0.95}]})
  else
    ~s({"category": "category_name", "confidence": 0.95})
  end}

  Rules:
  - confidence is a number between 0 and 1
  - Only use categories from the provided list
  - If no category fits, use category "unknown" with your confidence level
  """

  [
    %{role: "system", content: system_prompt},
    %{role: "user", content: text}
  ]
end
```

### Pattern 2: Retry with Exponential Backoff
**What:** Wrap LLM calls with retry logic that uses increasing delays
**When to use:** All LLM API calls
**Example:**
```elixir
# Source: OpenAI Cookbook best practices
defmodule Agentic.Executions.LLMUtils do
  @max_retries 3
  @initial_delay_ms 1000

  def call_with_retry(fun, opts \\ []) do
    max_retries = Keyword.get(opts, :max_retries, @max_retries)
    do_retry(fun, 0, max_retries, @initial_delay_ms)
  end

  defp do_retry(fun, attempt, max_retries, delay) when attempt < max_retries do
    case fun.() do
      {:ok, result} -> {:ok, result}
      {:error, {:api_error, 429, _}} = error ->
        # Rate limit - use longer backoff
        jittered_delay = delay + :rand.uniform(delay)
        Process.sleep(jittered_delay)
        do_retry(fun, attempt + 1, max_retries, delay * 2)
      {:error, {:api_error, status, _}} when status >= 500 ->
        # Server error - retry with backoff
        jittered_delay = delay + :rand.uniform(div(delay, 2))
        Process.sleep(jittered_delay)
        do_retry(fun, attempt + 1, max_retries, delay * 2)
      {:error, _} = error ->
        # Non-retryable error
        error
    end
  end

  defp do_retry(_fun, _attempt, _max_retries, _delay), do: {:error, :max_retries_exceeded}
end
```

### Pattern 3: Type Coercion for Extraction
**What:** Attempt to coerce extracted values to match schema types
**When to use:** Processing AI Extract results
**Example:**
```elixir
# Source: Context decisions + existing ExpressionEval patterns
defp coerce_value(value, "string"), do: {:ok, to_string(value)}
defp coerce_value(value, "number") when is_number(value), do: {:ok, value}
defp coerce_value(value, "number") when is_binary(value) do
  case Float.parse(value) do
    {num, _} -> {:ok, num}
    :error -> {:ok, nil}
  end
end
defp coerce_value(value, "integer") when is_integer(value), do: {:ok, value}
defp coerce_value(value, "integer") when is_binary(value) do
  case Integer.parse(value) do
    {num, _} -> {:ok, num}
    :error -> {:ok, nil}
  end
end
defp coerce_value(value, "boolean") when is_boolean(value), do: {:ok, value}
defp coerce_value("true", "boolean"), do: {:ok, true}
defp coerce_value("false", "boolean"), do: {:ok, false}
defp coerce_value(_, _), do: {:ok, nil}
```

### Anti-Patterns to Avoid
- **Hard-coding retry delays:** Use exponential backoff with jitter to avoid thundering herd
- **Skipping JSON validation:** Always validate LLM JSON output before using
- **Tight coupling to provider:** Keep provider-specific logic in adapters, not processors
- **Unbounded retries:** Always set max retry limits to prevent infinite loops

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| JSON Schema validation | Custom validation logic | ex_json_schema | Handles draft 4/6/7, nested schemas, refs |
| HTTP retry logic | Simple sleep/retry | Exponential backoff with jitter | Prevents rate limit cascades |
| JSON parsing | Manual string parsing | Jason.decode/1 | Handles all edge cases, fast |
| Confidence normalization | Manual clamping | min(1.0, max(0.0, confidence)) | Already built-in to Elixir |

**Key insight:** LLM output is inherently unreliable - validation and fallback logic is essential, not optional.

## Common Pitfalls

### Pitfall 1: Malformed JSON from LLM
**What goes wrong:** LLM returns invalid JSON (extra text, markdown code fences, truncated)
**Why it happens:** LLMs sometimes add explanatory text or formatting around JSON
**How to avoid:**
- Use low temperature (0.1-0.3) for consistent output
- Strip markdown code fences before parsing
- Retry once on parse failure with more explicit prompt
**Warning signs:** Jason.decode errors, unexpected {:error, _} from parsing

### Pitfall 2: Rate Limit Thundering Herd
**What goes wrong:** Multiple workflows hit rate limits simultaneously, all retry at same time
**Why it happens:** Fixed retry delays cause synchronized retries
**How to avoid:** Add random jitter to all retry delays
**Warning signs:** Repeated 429 errors even after retry

### Pitfall 3: Unhandled Unknown Categories
**What goes wrong:** LLM returns a category not in the user's list, code crashes
**Why it happens:** LLM may not perfectly follow instructions
**How to avoid:** Return "unknown" category instead of error when LLM response doesn't match
**Warning signs:** Pattern match errors, unexpected category values

### Pitfall 4: Deep Nested Schema Extraction Failures
**What goes wrong:** Deeply nested JSON schemas produce inconsistent results
**Why it happens:** LLMs struggle with complex nested structures
**How to avoid:** Validate schema depth, consider flattening very deep structures
**Warning signs:** null values at deep levels, schema validation failures

### Pitfall 5: Silent Type Coercion Failures
**What goes wrong:** Type coercion silently returns nil for valid-looking data
**Why it happens:** Edge cases in parsing (e.g., "42.5" to integer)
**How to avoid:** Log coercion failures at debug level for troubleshooting
**Warning signs:** Unexpected null values in output

## Code Examples

Verified patterns from official sources and existing codebase:

### Node Processor Structure (from existing ai_prompt.ex)
```elixir
defmodule Agentic.Executions.NodeProcessors.AIClassify do
  @moduledoc """
  Processor for AI Classify nodes.
  Categorizes input text into user-defined categories using LLM.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Credentials
  alias Agentic.LLM

  @impl true
  def execute(node, context) do
    config = node.config

    text = get_input_text(context, config)
    categories = config["categories"] || config[:categories] || []
    multi_label = config["multi_label"] || config[:multi_label] || false
    credential_id = config["credential_id"] || config[:credential_id]
    model = config["model"] || config[:model] || "gpt-4o-mini"

    with {:ok, llm_config} <- build_llm_config(credential_id, model),
         {:ok, response} <- call_llm_with_retry(llm_config, text, categories, multi_label),
         {:ok, result} <- parse_classification(response, categories) do
      {:ok, result}
    end
  end

  # ... implementation details
end
```

### Schema Validation (from ex_json_schema documentation)
```elixir
# Source: https://github.com/jonasschmidt/ex_json_schema
defp validate_extraction_result(data, schema) do
  resolved_schema = ExJsonSchema.Schema.resolve(schema)

  case ExJsonSchema.Validator.validate(resolved_schema, data) do
    :ok -> {:ok, data}
    {:error, errors} -> {:error, {:validation_failed, errors}}
  end
end
```

### Building LLM Config (from existing ai_prompt.ex)
```elixir
# Source: lib/agentic/executions/node_processors/ai_prompt.ex
defp build_llm_config(nil, model) do
  # No credential - use local LM Studio (development only)
  {:ok, %{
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
      {:ok, %{
        provider: credential.provider,
        api_key: config["api_key"],
        base_url: config["base_url"],
        model: model
      }}
    {:error, reason} ->
      {:error, {:credential_error, reason}}
  end
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Free-form JSON prompts | Structured Outputs (OpenAI) | Aug 2024 | Guaranteed schema conformance for OpenAI |
| Basic retry | Exponential backoff + jitter | Standard practice | Better rate limit handling |
| Manual JSON parsing | Tool use for extraction (Anthropic) | Nov 2025 | Strict mode ensures schema compliance |

**Deprecated/outdated:**
- OpenAI Assistants API: Deprecated Aug 2025, sunset Aug 2026 - use Chat Completions instead
- Simple `response_format: {type: "json_object"}`: Use `json_schema` type for better guarantees

## Open Questions

Things that couldn't be fully resolved:

1. **Anthropic Structured Outputs Availability**
   - What we know: Anthropic announced structured outputs in Nov 2025 (beta header required)
   - What's unclear: Whether current Agentic Anthropic adapter supports the beta header
   - Recommendation: Initially implement with prompt engineering; add native structured outputs later

2. **Token Limit Defaults**
   - What we know: Context decisions say "sensible default token limits, but configurable"
   - What's unclear: What constitutes "sensible" for classify vs extract
   - Recommendation: Default 1024 for classify, 2048 for extract; make configurable

3. **Schema Complexity Limits**
   - What we know: Very deep/complex schemas may confuse LLMs
   - What's unclear: Exact depth/complexity thresholds
   - Recommendation: Validate schema on node save; warn for depth > 4 levels

## Sources

### Primary (HIGH confidence)
- Existing codebase: `lib/agentic/executions/node_processors/ai_prompt.ex` - LLM integration pattern
- Existing codebase: `lib/agentic/llm/*.ex` - Provider adapter implementations
- Existing codebase: `lib/agentic/credentials.ex` - Credential system
- [ex_json_schema GitHub](https://github.com/jonasschmidt/ex_json_schema) - Schema validation API

### Secondary (MEDIUM confidence)
- [OpenAI Structured Outputs](https://platform.openai.com/docs/guides/structured-outputs) - JSON Schema format
- [Anthropic Tool Use](https://platform.claude.com/docs/en/docs/build-with-claude/tool-use) - Claude tool use API
- [OpenAI Rate Limit Handling](https://cookbook.openai.com/examples/how_to_handle_rate_limits) - Retry patterns
- [Prompt Engineering Guide](https://www.promptingguide.ai/prompts/classification) - Classification prompts

### Tertiary (LOW confidence)
- [LLM Text Classification Best Practices](https://www.helicone.ai/blog/text-classification-with-llms) - General patterns
- [Structured Data Extraction with LLMs](https://unstract.com/blog/comparing-approaches-for-using-llms-for-structured-data-extraction-from-pdfs/) - Extraction approaches

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - Using existing project dependencies plus well-established ex_json_schema
- Architecture: HIGH - Follows existing node processor patterns exactly
- Pitfalls: MEDIUM - Based on general LLM best practices, some project-specific validation needed

**Research date:** 2026-01-23
**Valid until:** 30 days (LLM APIs relatively stable, libraries mature)
