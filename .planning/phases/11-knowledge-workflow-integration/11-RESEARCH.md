# Phase 11: Knowledge Workflow Integration - Research

**Researched:** 2026-01-26
**Domain:** Hybrid search (pgvector + PostgreSQL full-text), LLM tool calling for RAG, Elixir/Ecto
**Confidence:** HIGH

## Summary

This phase integrates knowledge bases into the AI assistant workflow node as callable tools. The assistant autonomously decides when to search knowledge bases during conversation, and search results are synthesized into natural responses. Per CONTEXT.md decisions, knowledge bases are NOT a separate workflow node -- they are tools attached to the assistant.

The implementation requires three interconnected capabilities: (1) a hybrid search engine combining pgvector semantic search with PostgreSQL full-text search (tsvector/tsquery), (2) a knowledge search tool type that the AgentLoop/ToolRegistry can execute, and (3) a join table linking agents to knowledge sources with UI for configuration.

**Primary recommendation:** Add a `tsvector` generated column to `knowledge_chunks`, implement hybrid search using RRF (Reciprocal Rank Fusion) in a pure SQL function, expose knowledge bases as a new "knowledge" tool type in the ToolRegistry, and extend the agent/assistant node configuration UI to attach knowledge sources.

## Standard Stack

The established libraries/tools for this domain:

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| pgvector (pgvector-elixir) | Already installed | Semantic vector search via cosine distance | Already in use for conversation memory search |
| PostgreSQL tsvector/tsquery | Built-in (PG 14+) | Full-text keyword search with ranking | Native PostgreSQL feature, no additional deps |
| PostgreSQL GIN index | Built-in | Fast full-text search index | Standard index type for tsvector columns |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| Pgvector.Ecto.Query | Already installed | Ecto query macros for cosine_distance | All semantic search queries |
| Ecto fragment/2 | Built-in Ecto | Raw SQL for tsvector/tsquery/RRF | Full-text search and hybrid fusion |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| PostgreSQL tsvector | ParadeDB (pg_search) | BM25 scoring is better than ts_rank_cd but adds external extension dependency |
| RRF in SQL function | Elixir-side fusion | SQL function is faster (single roundtrip) and keeps ranking logic in DB |
| Vecto/Torus libraries | Custom implementation | These are thin wrappers; custom code is more maintainable for our specific hybrid search needs |

**Installation:**
No new dependencies required. All needed libraries are already installed:
- `pgvector` (pgvector-elixir) for vector operations
- `ecto` for database queries
- PostgreSQL for tsvector/GIN

## Architecture Patterns

### Recommended Changes to Existing Structure
```
lib/agentic/
├── knowledge/
│   ├── knowledge_source.ex       # Existing - no changes
│   ├── knowledge_chunk.ex        # Existing - add tsvector field
│   ├── search.ex                 # NEW - hybrid search engine
│   ├── chunker.ex                # Existing - no changes
│   ├── extractor.ex              # Existing - no changes
│   └── sanitizer.ex              # Existing - no changes
├── knowledge.ex                  # Existing - add search functions, agent-knowledge associations
├── agents/
│   ├── agent.ex                  # Existing - add knowledge_sources association
│   ├── tool.ex                   # Existing - add "knowledge" to @tool_types
│   └── tool_registry.ex          # Existing - add knowledge tool executor
├── executions/
│   ├── agent_loop.ex             # Existing - add knowledge tool context
│   └── node_processors/
│       └── ai_assistant.ex       # Existing - attach knowledge tools to assistant
priv/repo/migrations/
│   └── NNNN_add_knowledge_search.exs  # NEW - tsvector column, GIN index, join table
```

### Pattern 1: Hybrid Search with RRF (Reciprocal Rank Fusion)
**What:** Combine semantic (vector) and keyword (tsvector) search results using RRF scoring, implemented as a PostgreSQL function for single-roundtrip performance.
**When to use:** Every knowledge query (per CONTEXT.md: "always hybrid search")
**Example:**
```sql
-- PostgreSQL function for hybrid search
CREATE OR REPLACE FUNCTION knowledge_hybrid_search(
  query_text text,
  query_embedding vector(1536),
  source_ids uuid[],
  match_count int DEFAULT 10,
  rrf_k int DEFAULT 50,
  similarity_threshold float DEFAULT 0.3
)
RETURNS TABLE(
  chunk_id uuid,
  content text,
  chunk_index int,
  knowledge_source_id uuid,
  semantic_rank bigint,
  keyword_rank bigint,
  rrf_score numeric
)
LANGUAGE SQL STABLE AS $$
  WITH semantic AS (
    SELECT kc.id, kc.content, kc.chunk_index, kc.knowledge_source_id,
           rank() OVER (ORDER BY kc.embedding <=> query_embedding) AS rank_ix
    FROM knowledge_chunks kc
    WHERE kc.knowledge_source_id = ANY(source_ids)
      AND kc.embedding IS NOT NULL
      AND 1 - (kc.embedding <=> query_embedding) >= similarity_threshold
    ORDER BY kc.embedding <=> query_embedding
    LIMIT match_count * 2
  ),
  keyword AS (
    SELECT kc.id, kc.content, kc.chunk_index, kc.knowledge_source_id,
           rank() OVER (ORDER BY ts_rank_cd(kc.search_vector, plainto_tsquery('english', query_text)) DESC) AS rank_ix
    FROM knowledge_chunks kc
    WHERE kc.knowledge_source_id = ANY(source_ids)
      AND kc.search_vector @@ plainto_tsquery('english', query_text)
    ORDER BY rank_ix
    LIMIT match_count * 2
  )
  SELECT
    COALESCE(s.id, k.id) AS chunk_id,
    COALESCE(s.content, k.content) AS content,
    COALESCE(s.chunk_index, k.chunk_index) AS chunk_index,
    COALESCE(s.knowledge_source_id, k.knowledge_source_id) AS knowledge_source_id,
    s.rank_ix AS semantic_rank,
    k.rank_ix AS keyword_rank,
    COALESCE(1.0 / (rrf_k + s.rank_ix), 0.0) +
    COALESCE(1.0 / (rrf_k + k.rank_ix), 0.0) AS rrf_score
  FROM semantic s
  FULL OUTER JOIN keyword k ON s.id = k.id
  ORDER BY rrf_score DESC
  LIMIT match_count;
$$;
```
Source: [Jonathan Katz - Hybrid Search with PostgreSQL and pgvector](https://jkatz05.com/post/postgres/hybrid-search-postgres-pgvector/), [Supabase Hybrid Search Docs](https://supabase.com/docs/guides/ai/hybrid-search)

### Pattern 2: Knowledge as Agent Tools (Tool-Based RAG)
**What:** Knowledge bases are exposed to the LLM as callable tools. The assistant receives a `search_knowledge` tool definition and calls it when it needs information. The tool executes hybrid search and returns formatted results.
**When to use:** When the assistant node has knowledge bases attached.
**Example:**
```elixir
# Tool definition generated dynamically for each attached knowledge base
%{
  type: "function",
  function: %{
    name: "search_knowledge",
    description: "Search the attached knowledge bases for relevant information. Use this when you need to find specific facts, procedures, or details from documents.",
    parameters: %{
      "type" => "object",
      "properties" => %{
        "query" => %{
          "type" => "string",
          "description" => "The search query - be specific and include key terms"
        }
      },
      "required" => ["query"]
    }
  }
}
```

### Pattern 3: Agent-Knowledge Association via Join Table
**What:** A many-to-many relationship between agents and knowledge sources, enabling dynamic attachment/detachment without rebuilding workflows.
**When to use:** Linking knowledge bases to assistants in the configuration UI.
**Example:**
```elixir
# Migration: join table
create table(:agent_knowledge_sources, primary_key: false) do
  add :id, :binary_id, primary_key: true
  add :agent_id, references(:agents, type: :binary_id, on_delete: :delete_all), null: false
  add :knowledge_source_id, references(:knowledge_sources, type: :binary_id, on_delete: :delete_all), null: false
  timestamps(type: :utc_datetime)
end

create unique_index(:agent_knowledge_sources, [:agent_id, :knowledge_source_id])
```

### Pattern 4: Conversation-Aware Query Enhancement
**What:** Before searching, the system considers recent conversation context to build a better search query, not just the latest message. This is done by building a contextual query string from recent messages.
**When to use:** Always, per CONTEXT.md decision.
**Example:**
```elixir
defp build_search_query(user_query, conversation_messages) do
  # Take last 3 user messages for context
  recent_context =
    conversation_messages
    |> Enum.filter(fn msg -> msg.role == "user" end)
    |> Enum.take(-3)
    |> Enum.map(& &1.content)
    |> Enum.join(" ")

  # Combine current query with context for richer search
  "#{user_query} #{recent_context}"
  |> String.trim()
  |> String.slice(0, 1000)  # Limit query length
end
```

### Anti-Patterns to Avoid
- **Separate Knowledge Query node:** CONTEXT.md explicitly decides against this. Knowledge is a tool on the assistant, not a standalone node.
- **Exposing search mode to authors:** CONTEXT.md says always hybrid, zero configuration.
- **Showing raw chunks to end users:** Assistant must synthesize natural responses.
- **Caching search results:** CONTEXT.md says every search is fresh.
- **Dumping source citations to users:** Source attribution goes only to execution log for debugging.

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Full-text search ranking | Custom word-matching algorithm | PostgreSQL `ts_rank_cd` with `tsvector`/`tsquery` | Handles stemming, stop words, ranking natively |
| Rank fusion | Custom merge/sort algorithm | RRF (Reciprocal Rank Fusion) in SQL | Well-established algorithm, single SQL roundtrip |
| Vector similarity | Custom distance calculation | pgvector `<=>` operator (cosine distance) | Hardware-optimized, HNSW indexed |
| Text search index | Application-side keyword index | PostgreSQL GIN index on tsvector | Maintained automatically, transactionally consistent |
| Query tokenization | Custom text processing | `plainto_tsquery('english', text)` | Handles stemming, normalization automatically |

**Key insight:** PostgreSQL has world-class full-text search built in. Combined with pgvector for semantic search, both live in the same database with ACID guarantees and zero external dependencies. No need for Elasticsearch, Typesense, or any external search engine.

## Common Pitfalls

### Pitfall 1: Embedding Dimension Mismatch
**What goes wrong:** tsvector column added but embeddings have wrong dimensions, or search function uses wrong distance operator.
**Why it happens:** Existing chunks use 1536-dimension OpenAI embeddings. The hybrid search function must match.
**How to avoid:** Use the same 1536-dimension vectors already configured in the knowledge_chunks table. The HNSW index already uses `vector_cosine_ops`.
**Warning signs:** "different dimensions" errors from pgvector, empty search results.

### Pitfall 2: GIN Index on NULL tsvector Values
**What goes wrong:** Generated tsvector column has NULLs for chunks with empty or very short content, causing index bloat or missed results.
**Why it happens:** Some chunks may be very short metadata or have content that normalizes to empty.
**How to avoid:** Use `COALESCE` in the generated column expression. Filter on `search_vector IS NOT NULL` in queries.
**Warning signs:** Full-text search returns fewer results than expected.

### Pitfall 3: tsvector on Existing Data
**What goes wrong:** Adding a generated tsvector column to an existing table with data requires a table rewrite in PostgreSQL.
**Why it happens:** `ALTER TABLE ADD COLUMN ... GENERATED ALWAYS AS ... STORED` triggers a full table rewrite for existing rows.
**How to avoid:** This is fine for the current data volume. For large tables, consider a non-generated column with a backfill task. Given Phase 10 just created these tables, volume should be small.
**Warning signs:** Long migration times on large tables.

### Pitfall 4: Tool Execution Context Missing Knowledge Source IDs
**What goes wrong:** The knowledge search tool is called but doesn't know which knowledge sources to search because the agent-knowledge association wasn't passed through the context chain.
**Why it happens:** The AgentLoop builds tool context from the node config, but knowledge source IDs need to flow through to the ToolRegistry execution.
**How to avoid:** When building tools for an agent with attached knowledge sources, inject the source IDs into the tool's config so ToolRegistry has them during execution.
**Warning signs:** "No knowledge sources configured" errors, searches returning empty for agents that have sources attached.

### Pitfall 5: Embedding API Call per Search Query
**What goes wrong:** Each knowledge search requires an embedding API call to generate the query vector, adding latency and cost.
**Why it happens:** Hybrid search needs both a text query (for tsvector) AND a vector (for cosine similarity).
**How to avoid:** This is inherent to the architecture -- accept the embedding call as a necessary cost. The existing `Embeddings.OpenAI.embed/2` function handles this. One embedding per search is acceptable.
**Warning signs:** Slow search response times (>3s) -- usually means embedding API latency.

### Pitfall 6: Missing Org Scoping in Search
**What goes wrong:** Knowledge search crosses org boundaries, returning chunks from other organizations' documents.
**Why it happens:** The search function queries by source IDs without verifying org ownership.
**How to avoid:** The agent-knowledge association already scopes through the agent's org. But the search function should filter by source IDs (which are already org-scoped via the join table), not by raw chunk queries.
**Warning signs:** Results from documents the agent's org doesn't own.

## Code Examples

Verified patterns from the existing codebase:

### Ecto Query for Semantic Search (Existing Pattern)
```elixir
# Source: lib/agentic/conversations/memory_search.ex (existing code)
import Pgvector.Ecto.Query

query_vector = Pgvector.new(query_embedding)

from kc in KnowledgeChunk,
  where: kc.knowledge_source_id in ^source_ids,
  where: not is_nil(kc.embedding),
  select: %{
    id: kc.id,
    content: kc.content,
    chunk_index: kc.chunk_index,
    knowledge_source_id: kc.knowledge_source_id,
    similarity: 1 - cosine_distance(kc.embedding, ^query_vector)
  },
  where: fragment("1 - (? <=> ?)", kc.embedding, ^query_vector) >= ^threshold,
  order_by: [asc: cosine_distance(kc.embedding, ^query_vector)],
  limit: ^limit
```

### Full-Text Search with Ecto Fragment
```elixir
# Full-text search using Ecto fragment for tsvector/tsquery
from kc in KnowledgeChunk,
  where: kc.knowledge_source_id in ^source_ids,
  where: fragment("? @@ plainto_tsquery('english', ?)", kc.search_vector, ^query_text),
  select: %{
    id: kc.id,
    content: kc.content,
    chunk_index: kc.chunk_index,
    knowledge_source_id: kc.knowledge_source_id,
    rank: fragment("ts_rank_cd(?, plainto_tsquery('english', ?))", kc.search_vector, ^query_text)
  },
  order_by: [desc: fragment("ts_rank_cd(?, plainto_tsquery('english', ?))", kc.search_vector, ^query_text)],
  limit: ^limit
```

### Tool Execution for Knowledge Search
```elixir
# In ToolRegistry, handling "knowledge" tool type
defp execute_knowledge_tool(tool_config, arguments, context) do
  query = arguments["query"]
  source_ids = tool_config["knowledge_source_ids"] || []
  credential_id = tool_config["embedding_credential_id"]

  case Agentic.Knowledge.Search.hybrid_search(query,
    source_ids: source_ids,
    credential_id: credential_id,
    limit: 8
  ) do
    {:ok, results} ->
      formatted = format_knowledge_results(results)
      {:ok, %{results: formatted, query: query, result_count: length(results)}}

    {:error, reason} ->
      {:error, "Knowledge search failed: #{inspect(reason)}"}
  end
end
```

### Migration for tsvector Generated Column
```elixir
# Add tsvector column and GIN index to knowledge_chunks
execute("""
  ALTER TABLE knowledge_chunks
  ADD COLUMN search_vector tsvector
  GENERATED ALWAYS AS (to_tsvector('english', coalesce(content, ''))) STORED
""")

create index(:knowledge_chunks, [:search_vector],
  using: :gin,
  name: :knowledge_chunks_search_vector_idx
)
```

### Execution Log Entry Format
```elixir
# Minimal execution log for knowledge search (per CONTEXT.md)
%{
  tool: "search_knowledge",
  query: query_text,
  sources_searched: source_ids,
  results_returned: length(results),
  sources_used: Enum.map(results, fn r ->
    %{
      source_name: r.source_name,
      chunk_index: r.chunk_index,
      score: r.rrf_score
    }
  end)
}
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Keyword-only search | Hybrid search (semantic + keyword) | 2023-2024 | Much better recall, handles synonyms and intent |
| Custom RAG pipelines | Tool-based RAG (LLM decides when to search) | 2024-2025 | More natural conversations, fewer unnecessary searches |
| Separate vector DBs (Pinecone, etc.) | pgvector in PostgreSQL | 2023-2024 | Simpler architecture, ACID guarantees, no external deps |
| tsvector with ts_rank | BM25 scoring (ParadeDB) | 2024-2025 | Better relevance ranking, but adds dependency |
| Fixed retrieval pipelines | Agent-controlled retrieval | 2025-2026 | LLM autonomously decides when/what to search |

**Deprecated/outdated:**
- Separate Elasticsearch/Meilisearch for full-text: PostgreSQL tsvector is sufficient for this use case
- Always-retrieve RAG (retrieve on every message): Tool-based approach lets the LLM decide when retrieval is needed
- IVFFlat indexes: HNSW is now the standard for pgvector (already using HNSW in this codebase)

## Claude's Discretion Recommendations

Per CONTEXT.md, these areas are left to Claude's discretion:

### Number of Chunks Returned per Search
**Recommendation:** Return up to 8 chunks per search. This balances context quality (more chunks = more info) with token cost (each chunk consumes context window). The LLM can always search again if needed.
**Rationale:** 8 chunks of ~512 tokens each = ~4096 tokens, which fits comfortably in the context window while providing diverse coverage. This is the standard in production RAG systems.

### Hybrid Search Weighting Strategy
**Recommendation:** Use fixed equal weighting (1.0 semantic + 1.0 keyword) with RRF k=50.
**Rationale:** Adaptive weighting adds complexity without proven benefit for document-level RAG. RRF naturally balances the two methods. The `rrf_k=50` value is the established default that prevents top-ranked results from dominating.

### Conversation Context Incorporation
**Recommendation:** Extract the last 3 user messages and concatenate them with the current search query to create a richer query string. Use this combined string for both the embedding generation and the tsvector search.
**Rationale:** Simple and effective. More sophisticated approaches (query rewriting with LLM) add latency and cost. The concatenation approach handles most cases where recent context improves search quality.

### Relevance Threshold Value
**Recommendation:** Use 0.3 cosine similarity as the minimum threshold for semantic results. For keyword results, rely on PostgreSQL's built-in `@@ tsquery` matching (which already filters irrelevant results).
**Rationale:** 0.3 is permissive enough to avoid missing relevant results while filtering obvious noise. The RRF fusion naturally de-prioritizes low-quality matches even if they pass the threshold. If knowledge base has no relevant answer, returning empty results lets the assistant fall back to general knowledge (per CONTEXT.md).

### Execution Log Format and Detail Level
**Recommendation:** Log to the node execution `output` map with a `knowledge_searches` key containing an array of search events. Each event records: query text, number of results, and source names used. Keep it minimal per CONTEXT.md decision.
**Rationale:** This gives workflow authors enough debugging info without bloating execution logs. The data is already available in the node execution output (stored in `workflow_node_executions.output` JSONB column).

## Open Questions

Things that couldn't be fully resolved:

1. **Knowledge base grouping concept**
   - What we know: Currently there's no "knowledge base" entity -- only individual `knowledge_sources`. The CONTEXT.md talks about "knowledge bases" (plural) being attached to an assistant.
   - What's unclear: Should we add a `knowledge_base` parent entity that groups multiple sources, or should we simply treat each `knowledge_source` as a standalone "knowledge base" and let authors attach individual sources?
   - Recommendation: For Phase 11, treat each `knowledge_source` as a "knowledge base" (they already represent individual documents). Create the join table directly between `agents` and `knowledge_sources`. A grouping concept can be added in Phase 17 (Advanced Knowledge Sources) if needed.

2. **Embedding credential for search queries**
   - What we know: Semantic search requires generating an embedding for the query text. The existing knowledge sources use a credential during the embedding phase (in the document processor worker).
   - What's unclear: Where does the embedding credential come from at query time? The agent has a `credential_id` for the LLM, but needs an embedding credential for search.
   - Recommendation: Store the `embedding_credential_id` on the agent's settings (already has a `settings` JSONB column) or on the join table. The assistant node config can expose this field.

3. **Concurrent search across multiple knowledge sources**
   - What we know: An agent can have multiple knowledge sources attached. The hybrid search SQL function accepts an array of source IDs.
   - What's unclear: Should searches across many sources be a single query (with `ANY(source_ids)`) or parallel queries per source?
   - Recommendation: Single query with `source_ids = ANY(array)`. PostgreSQL handles this efficiently, and the HNSW index works across all chunks regardless of source.

## Sources

### Primary (HIGH confidence)
- Existing codebase analysis: `lib/agentic/knowledge/`, `lib/agentic/agents/`, `lib/agentic/conversations/memory_search.ex`, `lib/agentic/executions/agent_loop.ex`
- [pgvector-elixir GitHub](https://github.com/pgvector/pgvector-elixir) - Ecto query macros, vector operations
- PostgreSQL tsvector/tsquery - Built-in full-text search documentation

### Secondary (MEDIUM confidence)
- [Jonathan Katz - Hybrid Search with PostgreSQL and pgvector](https://jkatz05.com/post/postgres/hybrid-search-postgres-pgvector/) - RRF implementation pattern
- [Supabase Hybrid Search Docs](https://supabase.com/docs/guides/ai/hybrid-search) - Hybrid search SQL function pattern
- [Vecto (archived) - Hybrid Search with Postgres and Ecto](https://github.com/agoodway/vecto) - Elixir migration patterns for tsvector + pgvector
- [Peter Ullrich - Full-text Search with Postgres and Ecto](https://peterullrich.com/complete-guide-to-full-text-search-with-postgres-and-ecto) - Ecto fragment patterns for tsvector

### Tertiary (LOW confidence)
- [ParadeDB - Hybrid Search Missing Manual](https://www.paradedb.com/blog/hybrid-search-in-postgresql-the-missing-manual) - BM25 alternative (NOT recommended, adds dependency)

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - All components already in use (pgvector, PostgreSQL tsvector, Ecto)
- Architecture: HIGH - Patterns verified against existing codebase (MemorySearch, AgentLoop, ToolRegistry)
- Pitfalls: HIGH - Identified from existing code patterns and PostgreSQL documentation
- Claude's Discretion recommendations: MEDIUM - Based on industry standards and codebase analysis

**Research date:** 2026-01-26
**Valid until:** 2026-02-26 (stable; PostgreSQL and pgvector APIs don't change frequently)
