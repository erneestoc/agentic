# Phase 5: Agentic Execution - Research

**Researched:** 2026-01-23
**Domain:** Agentic AI execution with conversation memory, tool selection, cost limits, and semantic search
**Confidence:** HIGH

## Summary

This research covers implementing autonomous AI agent execution within the existing Elixir/Phoenix workflow platform. The phase requires four key capabilities: (1) conversation memory persisted as database rows, (2) autonomous tool calling (HTTP, MCP) based on context, (3) configurable iteration and cost limits, and (4) semantic search over conversation history using pgvector.

The existing codebase provides strong foundations: LLM adapters already return token usage, MCP integration is complete via hermes_mcp, and the Conversations schema already supports messages with tool_calls/tool_results. The primary work involves creating an agent loop processor, extending conversation storage for embedding support, and implementing cost tracking.

**Primary recommendation:** Build an `agent` node type with a ReAct-style loop that uses the existing LLM adapters and MCP infrastructure. Store messages in the existing `conversation_messages` table with a new embedding column. Use pgvector for semantic search and track tokens at the execution level for cost enforcement.

## Standard Stack

The established libraries/tools for this domain:

### Core

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| pgvector | ~> 0.3.0 | Vector storage and similarity search | Official Elixir binding, 500K+ downloads, supports HNSW/IVFFlat indexing |
| Bumblebee | ~> 0.6.0 | Local sentence-transformers embeddings | Part of Nx ecosystem, runs models locally without API calls |

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| Req | (already in project) | OpenAI Embeddings API calls | When using remote embedding providers |
| hermes_mcp | ~> 0.14.1 (already in project) | MCP tool execution | Already integrated for Phase 4 |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| pgvector | Vettore (in-memory) | Vettore is faster but ephemeral; pgvector persists and scales |
| Bumblebee local | OpenAI API only | Bumblebee avoids API costs but requires ~2GB RAM for models |
| Custom token tracking | Langfuse/Portkey | External services add complexity; built-in tracking is simpler |

**Installation:**

```elixir
# mix.exs - new dependencies
{:pgvector, "~> 0.3.0"},
{:bumblebee, "~> 0.6.0"},
{:exla, "~> 0.9.0"}  # For GPU/CPU acceleration of Bumblebee

# Note: Bumblebee is optional if only using remote embeddings
```

## Architecture Patterns

### Recommended Project Structure

```
lib/agentic/
├── executions/
│   ├── node_processors/
│   │   └── agent.ex           # New agent node processor
│   ├── agent_loop.ex          # ReAct loop implementation
│   └── token_tracker.ex       # Token/cost tracking module
├── conversations/
│   ├── message.ex             # Extend with embedding field
│   └── memory_search.ex       # Semantic search over history
├── embeddings/
│   ├── provider.ex            # Embedding provider behaviour
│   ├── openai.ex              # OpenAI embeddings implementation
│   └── bumblebee.ex           # Local Bumblebee implementation
└── agents/
    └── tool_registry.ex       # Per-agent tool configuration
```

### Pattern 1: ReAct Agent Loop

**What:** Reason-Act-Observe loop with configurable termination conditions
**When to use:** Agent nodes that autonomously call tools
**Example:**

```elixir
# Source: Anthropic agent best practices
defmodule Agentic.Executions.AgentLoop do
  @default_max_iterations 10

  def run(agent_config, initial_context, opts \\ []) do
    max_iterations = Keyword.get(opts, :max_iterations, @default_max_iterations)
    cost_cap = Keyword.get(opts, :cost_cap)

    initial_state = %{
      iteration: 0,
      total_tokens: 0,
      messages: [],
      status: :running
    }

    do_loop(agent_config, initial_context, initial_state, max_iterations, cost_cap)
  end

  defp do_loop(_config, _context, %{iteration: n} = state, max, _cap) when n >= max do
    {:ok, %{state | status: :max_iterations_reached}}
  end

  defp do_loop(_config, _context, %{total_tokens: t} = state, _max, cap)
       when is_number(cap) and t >= cap do
    {:ok, %{state | status: :cost_cap_reached}}
  end

  defp do_loop(config, context, state, max_iterations, cost_cap) do
    # 1. Call LLM with tools
    case call_llm_with_tools(config, state.messages, context) do
      {:ok, %{tool_calls: [], content: response, usage: usage}} ->
        # No tool calls = agent is done
        {:ok, %{state |
          status: :completed,
          final_response: response,
          total_tokens: state.total_tokens + usage.total_tokens
        }}

      {:ok, %{tool_calls: tool_calls, usage: usage}} ->
        # Execute tools and continue
        tool_results = execute_tools(tool_calls, config.available_tools)
        new_state = %{state |
          iteration: state.iteration + 1,
          total_tokens: state.total_tokens + usage.total_tokens,
          messages: state.messages ++ format_turn(tool_calls, tool_results)
        }
        do_loop(config, context, new_state, max_iterations, cost_cap)

      {:error, reason} ->
        {:error, reason}
    end
  end
end
```

### Pattern 2: Parallel Tool Execution

**What:** Execute multiple tool calls concurrently when LLM requests them
**When to use:** When LLM returns multiple tool_use blocks in one response
**Example:**

```elixir
# Source: Anthropic tool use docs
defp execute_tools(tool_calls, available_tools) do
  tool_calls
  |> Task.async_stream(fn tool_call ->
    tool = find_tool(tool_call.name, available_tools)
    result = execute_single_tool(tool, tool_call.input)
    %{tool_use_id: tool_call.id, content: result}
  end, max_concurrency: 5, timeout: 30_000)
  |> Enum.map(fn {:ok, result} -> result end)
end
```

### Pattern 3: Configurable Embedding Provider

**What:** Abstract embedding generation behind behaviour for provider flexibility
**When to use:** Support both local (Bumblebee) and remote (OpenAI) embeddings
**Example:**

```elixir
# Source: pgvector-elixir examples
defmodule Agentic.Embeddings.Provider do
  @callback embed(text :: String.t()) :: {:ok, [float()]} | {:error, term()}
  @callback embed_batch(texts :: [String.t()]) :: {:ok, [[float()]]} | {:error, term()}
  @callback dimension() :: pos_integer()
end

defmodule Agentic.Embeddings.OpenAI do
  @behaviour Agentic.Embeddings.Provider

  @impl true
  def embed(text) do
    case call_openai_embeddings([text]) do
      {:ok, [embedding]} -> {:ok, embedding}
      error -> error
    end
  end

  @impl true
  def dimension, do: 1536  # text-embedding-3-small
end

defmodule Agentic.Embeddings.Bumblebee do
  @behaviour Agentic.Embeddings.Provider

  @impl true
  def embed(text) do
    # Requires Nx.Serving setup
    %{embedding: tensor} = Nx.Serving.run(:embedding_serving, text)
    {:ok, Nx.to_flat_list(tensor)}
  end

  @impl true
  def dimension, do: 384  # all-MiniLM-L6-v2
end
```

### Pattern 4: Session-Scoped Conversation Memory

**What:** Conversation isolation based on node configuration
**When to use:** Different agent nodes need different memory scopes
**Example:**

```elixir
defmodule Agentic.Conversations.Memory do
  def get_context(node_config, execution) do
    case node_config["session_scope"] do
      "isolated" ->
        # Fresh context per execution
        []

      "persistent" ->
        # Load from user's conversation history
        user_id = execution.trigger_data["user_id"]
        load_user_history(user_id, node_config["agent_id"])

      "workflow" ->
        # Shared across workflow executions
        load_workflow_history(execution.workflow_id)
    end
  end
end
```

### Anti-Patterns to Avoid

- **Unbounded iterations:** Always enforce max_iterations. The decision to default to 10 is good.
- **Blocking tool calls:** Use Task.async_stream for parallel execution, but with timeouts.
- **Embedding everything:** Only embed meaningful content (user messages, final responses) not tool results.
- **No graceful degradation:** Handle embedding service failures gracefully; agent should work without semantic search.

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Vector similarity search | Custom distance calculations | pgvector operators (l2_distance, cosine_distance) | Database-level indexing, optimized for large datasets |
| Sentence embeddings | Custom embedding logic | Bumblebee + sentence-transformers or OpenAI API | Pre-trained models, normalized outputs |
| Token counting | Manual string counting | LLM API usage response fields | Already returned by Anthropic/OpenAI APIs |
| Tool schema validation | Custom JSON validation | ex_json_schema (already in project) | Handles complex schemas, edge cases |
| Retry with backoff | Simple retry loops | Existing LLMUtils.call_with_retry/2 | Already implements exponential backoff with jitter |

**Key insight:** The existing codebase already has token usage tracking in LLM responses and retry logic in LLMUtils. The main work is aggregating tokens across iterations and enforcing limits.

## Common Pitfalls

### Pitfall 1: Infinite Agent Loops

**What goes wrong:** Agent keeps calling tools without converging to an answer
**Why it happens:** Unclear stopping criteria, circular tool dependencies, ambiguous goals
**How to avoid:**
- Enforce max_iterations (already decided: 10 default)
- Track if same tool called with same args twice
- Include "done" signal in system prompt
**Warning signs:** Token usage growing without convergence, repeated tool calls

### Pitfall 2: Context Window Overflow

**What goes wrong:** Conversation history exceeds model's context window
**Why it happens:** Long sessions, verbose tool results, no pruning strategy
**How to avoid:**
- Implement sliding window or summarization (Claude's discretion area)
- Store full history in DB, only inject relevant subset
- Truncate tool results that exceed threshold
**Warning signs:** API errors about token limits, slow response times

### Pitfall 3: Embedding Dimension Mismatch

**What goes wrong:** Cannot search embeddings from different providers
**Why it happens:** OpenAI uses 1536d, Bumblebee uses 384d, mixing providers
**How to avoid:**
- Store provider info with embedding
- Use separate vector columns per provider OR
- Standardize on single provider per deployment
**Warning signs:** Zero results from similarity search, distance values all similar

### Pitfall 4: Cost Tracking Race Conditions

**What goes wrong:** Cost cap exceeded before enforcement
**Why it happens:** Async tool execution, tokens counted after response
**How to avoid:**
- Check token count BEFORE next iteration, not after
- Account for expected response tokens (estimate from model)
- Use conservative cap (90% of actual limit)
**Warning signs:** Actual costs exceeding configured caps

### Pitfall 5: Tool Error Cascades

**What goes wrong:** Single tool failure crashes entire agent loop
**Why it happens:** Unhandled errors, no error-to-message conversion
**How to avoid:**
- Catch tool errors and feed back to agent as message
- Let agent retry or choose alternative approach
- Log errors but continue iteration
**Warning signs:** Agent loop exits on first tool error

## Code Examples

Verified patterns from official sources:

### pgvector Setup for Ecto

```elixir
# Source: https://github.com/pgvector/pgvector-elixir

# 1. lib/postgrex_types.ex
Postgrex.Types.define(
  Agentic.PostgrexTypes,
  Pgvector.extensions() ++ Ecto.Adapters.Postgres.extensions(),
  []
)

# 2. config/config.exs
config :agentic, Agentic.Repo, types: Agentic.PostgrexTypes

# 3. Migration
defmodule Agentic.Repo.Migrations.AddVectorSupport do
  use Ecto.Migration

  def up do
    execute "CREATE EXTENSION IF NOT EXISTS vector"
  end

  def down do
    execute "DROP EXTENSION IF EXISTS vector"
  end
end

# 4. Add embedding to messages
defmodule Agentic.Repo.Migrations.AddMessageEmbeddings do
  use Ecto.Migration

  def change do
    alter table(:conversation_messages) do
      add :embedding, :vector, size: 1536  # OpenAI dimension
    end

    # HNSW index for fast similarity search
    create index(:conversation_messages,
      ["embedding vector_cosine_ops"],
      using: :hnsw,
      name: :messages_embedding_idx
    )
  end
end
```

### Similarity Search Query

```elixir
# Source: pgvector-elixir examples
import Pgvector.Ecto.Query

def search_similar_messages(query_embedding, user_id, limit \\ 5) do
  from(m in Message,
    join: c in assoc(m, :conversation),
    where: c.user_id == ^user_id,
    where: not is_nil(m.embedding),
    order_by: cosine_distance(m.embedding, ^Pgvector.new(query_embedding)),
    limit: ^limit,
    select: %{
      content: m.content,
      distance: cosine_distance(m.embedding, ^Pgvector.new(query_embedding))
    }
  )
  |> Repo.all()
end
```

### Bumblebee Embedding Setup

```elixir
# Source: https://samrat.me/til-creating-sentence-transformers-embeddings-from-bumblebee/

defmodule Agentic.Embeddings.BumblebeeServer do
  use GenServer

  def start_link(_opts) do
    GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  end

  def embed(text) do
    GenServer.call(__MODULE__, {:embed, text}, 30_000)
  end

  @impl true
  def init(_) do
    {:ok, model_info} = Bumblebee.load_model(
      {:hf, "sentence-transformers/all-MiniLM-L6-v2"}
    )
    {:ok, tokenizer} = Bumblebee.load_tokenizer(
      {:hf, "sentence-transformers/all-MiniLM-L6-v2"}
    )

    serving = Bumblebee.Text.TextEmbedding.text_embedding(
      model_info,
      tokenizer,
      output_pool: :mean_pooling,
      output_attribute: :hidden_state,
      embedding_processor: :l2_norm
    )

    {:ok, %{serving: serving}}
  end

  @impl true
  def handle_call({:embed, text}, _from, state) do
    result = Nx.Serving.run(state.serving, text)
    embedding = result.embedding |> Nx.to_flat_list()
    {:reply, {:ok, embedding}, state}
  end
end
```

### Tool Call Format (Anthropic)

```elixir
# Source: https://platform.claude.com/docs/en/agents-and-tools/tool-use/implement-tool-use

# Format tools for Anthropic API
def format_tools_for_anthropic(tools) do
  Enum.map(tools, fn tool ->
    %{
      name: tool.name,
      description: tool.description,
      input_schema: tool.parameters_schema
    }
  end)
end

# Parse tool_use response
def extract_tool_calls(response) do
  response.content
  |> Enum.filter(fn block -> block["type"] == "tool_use" end)
  |> Enum.map(fn block ->
    %{
      id: block["id"],
      name: block["name"],
      input: block["input"]
    }
  end)
end

# Format tool results for next turn
def format_tool_results(tool_results) do
  %{
    role: "user",
    content: Enum.map(tool_results, fn result ->
      %{
        type: "tool_result",
        tool_use_id: result.tool_use_id,
        content: Jason.encode!(result.content)
      }
    end)
  }
end
```

### Token Tracking Aggregation

```elixir
# Using existing LLM response structure
defmodule Agentic.Executions.TokenTracker do
  defstruct [:input_tokens, :output_tokens, :total_tokens]

  def new do
    %__MODULE__{input_tokens: 0, output_tokens: 0, total_tokens: 0}
  end

  def add(%__MODULE__{} = tracker, %{usage: usage}) do
    %__MODULE__{
      input_tokens: tracker.input_tokens + (usage.prompt_tokens || 0),
      output_tokens: tracker.output_tokens + (usage.completion_tokens || 0),
      total_tokens: tracker.total_tokens + (usage.total_tokens || 0)
    }
  end

  def exceeds_cap?(%__MODULE__{total_tokens: total}, cap) when is_number(cap) do
    total >= cap
  end
  def exceeds_cap?(_, _), do: false
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| ReAct with explicit reasoning | Tool use with structured output | Claude 3+ (2024) | Cleaner loops, less prompt engineering |
| Function calling only | Parallel tool execution | OpenAI/Anthropic 2024 | More efficient multi-step tasks |
| External vector DBs (Pinecone) | pgvector in Postgres | pgvector 0.5+ (2024) | Simpler stack, no external dependency |
| Token counting libraries | API response usage fields | All major providers | No need for tokenizer libraries |

**Deprecated/outdated:**
- Manual token counting with tiktoken - now use API response
- ReAct explicit prompting - tool calling handles this
- Separate vector database services - pgvector sufficient for most use cases

## Open Questions

Things that couldn't be fully resolved:

1. **Context window pruning strategy (Claude's discretion)**
   - What we know: Sliding window and summarization both work
   - What's unclear: Best approach for this specific use case
   - Recommendation: Start with simple truncation, add summarization if needed

2. **Org-level default limits (Claude's discretion)**
   - What we know: Can be stored in organizations table
   - What's unclear: UI/UX for configuring these
   - Recommendation: Add columns to organizations, use node config to override

3. **Which content to embed (Claude's discretion)**
   - What we know: User messages most valuable, tool results often noise
   - What's unclear: Whether to embed agent responses
   - Recommendation: Embed user messages and final agent responses, skip tool results

4. **Vector column dimension**
   - What we know: OpenAI uses 1536, Bumblebee uses 384
   - What's unclear: Which to default to
   - Recommendation: Use 1536 (OpenAI default), require explicit Bumblebee opt-in

## Sources

### Primary (HIGH confidence)
- [pgvector-elixir GitHub](https://github.com/pgvector/pgvector-elixir) - Setup, schema, queries
- [Anthropic Tool Use Docs](https://platform.claude.com/docs/en/agents-and-tools/tool-use/implement-tool-use) - Tool format, parallel execution
- [Anthropic Building Effective Agents](https://www.anthropic.com/engineering/building-effective-agents) - Loop patterns, stopping conditions

### Secondary (MEDIUM confidence)
- [Bumblebee Sentence-Transformers](https://samrat.me/til-creating-sentence-transformers-embeddings-from-bumblebee/) - Local embedding config
- [Adding Embeddings to Phoenix](https://dev.to/byronsalty/adding-embeddings-to-a-phoenix-app-120a) - Integration patterns

### Tertiary (LOW confidence)
- Token counting approaches - not verified for Elixir specifically, but API usage fields are standard

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - pgvector and Bumblebee are well-documented with Elixir examples
- Architecture: HIGH - Patterns verified against official Anthropic docs and existing codebase
- Pitfalls: MEDIUM - Based on general agent development experience, some Elixir-specific

**Research date:** 2026-01-23
**Valid until:** 2026-02-23 (30 days - stable patterns)
