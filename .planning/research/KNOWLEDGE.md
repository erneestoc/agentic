# Knowledge Systems Research

**Project:** Agentic v2.0 - Knowledge Infrastructure
**Researched:** 2026-01-25
**Domain:** Multi-source knowledge ingestion for RAG-powered workflow automation
**Overall Confidence:** MEDIUM-HIGH

## Executive Summary

Modern knowledge management for workflow automation requires a multi-layered ingestion system capable of handling documents (PDF, DOCX, text), API/database connections (real-time and cached), and web crawlers for external content indexing. The existing Agentic infrastructure with pgvector semantic search and OpenAI embeddings provides a solid foundation to extend.

**Key findings:**

1. **Hybrid search is essential** - Pure vector search misses keyword-exact matches; pure BM25 misses semantic relationships. PostgreSQL now supports both via pgvector + pg_textsearch/ParadeDB extensions.

2. **Chunking strategy matters more than model choice** - Semantic chunking with size constraints (200-1000 tokens, 10-20% overlap) outperforms naive fixed-size by 20-30% in retrieval accuracy.

3. **Multi-tenant isolation is critical** - Organization-scoped metadata filtering on vector queries is the recommended pattern for SaaS. Agentic already has this pattern in MemorySearch.

4. **Security is a first-order concern** - External content ingestion opens indirect prompt injection vectors. Content sanitization and schema validation are required for any crawled or user-uploaded content.

5. **Competitors are weak here** - n8n has RAG workflow templates but no native knowledge base. Zapier has "Central" AI but limited RAG capabilities. This is a differentiation opportunity.

---

## Ingestion Patterns

### Document Ingestion

**Supported formats (prioritized for v2.0):**

| Format | Priority | Existing Support | Implementation |
|--------|----------|------------------|----------------|
| PDF | P0 | Yes (LLM Vision) | Extend DocumentProcessor |
| Images (PNG/JPEG/WEBP) | P0 | Yes (LLM Vision) | Already works |
| Plain text (.txt, .md) | P0 | No | Direct ingestion, no parsing needed |
| DOCX | P1 | No | Requires library (see Stack section) |
| CSV/JSON | P1 | No | Direct parsing with Jason/NimbleCSV |
| HTML | P2 | No | Content extraction (Floki) |

**Document processing pipeline:**

```
Upload/URL → Validation → Type Detection → Extraction → Chunking → Embedding → Storage
                ↓              ↓               ↓            ↓           ↓
           Size limits    Magic bytes    Provider      Semantic    OpenAI API
           Format check   MIME type      routing       chunking    text-embedding-3-small
```

**Existing infrastructure to leverage:**

- `Agentic.DocumentProcessing.DocumentProcessor` - Already handles PDF/image via LLM Vision
- `Agentic.Embeddings.OpenAI` - Batch embedding with text-embedding-3-small (1536 dimensions)
- `Agentic.Conversations.MemorySearch` - pgvector semantic search with org scoping

**Chunking strategy recommendation:**

Use **semantic chunking with size constraints** (the "hybrid" approach gaining traction in 2026):

1. Split by semantic boundaries (paragraphs, sections) first
2. Enforce minimum chunk size (200 tokens) - merge small chunks
3. Enforce maximum chunk size (1000 tokens) - split within semantic sections
4. Apply 10-20% overlap for context continuity

This approach balances semantic coherence with practical constraints. For structured documents (CSV, JSON, API responses), fixed-size chunking is acceptable since structure provides implicit boundaries.

**Elixir implementation notes:**

- No native Elixir equivalent to LangChain's text splitters
- Implement custom chunking module in Elixir using:
  - `String.split/3` with paragraph/sentence boundaries
  - Token counting via simple heuristic (chars / 4) or exact via tokenizer
  - Overlap window management

### API/Database Connections

**Connection types:**

| Type | Update Strategy | Use Case |
|------|-----------------|----------|
| Real-time query | On-demand, no caching | Live inventory, pricing |
| Cached with refresh | TTL-based invalidation | Product catalogs, user profiles |
| Snapshot ingest | Scheduled bulk sync | Historical data, archives |

**Recommended architecture:**

```elixir
defmodule Agentic.Knowledge.Sources.APIConnector do
  @moduledoc """
  Connects to external APIs and databases as knowledge sources.
  Supports real-time, cached, and snapshot modes.
  """

  @type mode :: :realtime | :cached | :snapshot
  @type refresh_strategy :: :on_query | {:ttl, pos_integer()} | {:schedule, Cron.t()}

  @callback fetch(query :: map(), opts :: keyword()) :: {:ok, list(map())} | {:error, term()}
  @callback schema() :: map()  # JSON Schema for validation
end
```

**Real-time vs cached trade-offs:**

- **Real-time:** Higher latency (network call on every query), always fresh, higher API costs
- **Cached:** Lower latency, may serve stale data, requires invalidation strategy
- **Recommendation:** Default to cached with 5-minute TTL; allow user override

**Database connector patterns:**

- Use Ecto's dynamic repo pattern for multi-database connections
- Support: PostgreSQL, MySQL, SQLite (read-only mirrors)
- Schema mapping: Store source schema metadata for intelligent querying
- Consider Broadway for high-volume database sync scenarios

### Web Crawlers

**Elixir options evaluated:**

| Library | Status | Recommendation |
|---------|--------|----------------|
| Crawly | Active (v0.17.2) | **Recommended** - Scrapy-like, well-maintained |
| Crawler (fredwu) | Less active | Alternative if Crawly insufficient |
| Custom GenStage | N/A | For specialized requirements only |

**Crawly features relevant to Agentic:**

- Spider modules define crawl behavior per site
- Pipeline architecture for item processing
- Request filtering (robots.txt, domain restrictions)
- Rate limiting and concurrency control
- Browser rendering support (via Splash - note: deprecated, consider Playwright alternatives)

**Recommended crawl architecture:**

```
Spider Definition → Crawl Queue (Oban) → Fetch → Extract → Sanitize → Chunk → Embed
       ↓                  ↓                ↓         ↓          ↓
   User config      Rate limited      Crawly    Floki      Security
   Site rules       Per domain        HTTP      Readability  filters
```

**Content extraction approach:**

1. Use Crawly for crawl orchestration
2. Use Floki for HTML parsing (already in deps via other libs)
3. Use Readability-style extraction for main content (avoid nav/footer/ads)
4. Strip HTML, retain semantic structure (headings, lists)

**Legal/ethical considerations:**

- Respect robots.txt (Crawly does this by default)
- Implement rate limiting (1 req/sec default, configurable)
- Store crawl metadata (last_crawled, source_url, robots_rules)
- Allow users to specify allowed/blocked domains
- Terms of service review for each crawled site (user responsibility, document in UI)

---

## RAG Architecture

### Query Flow

**Recommended RAG pipeline:**

```
User Query → Query Analysis → Retrieval → Reranking → Context Assembly → Generation
     ↓             ↓              ↓            ↓              ↓
  Natural      Entity extract   Hybrid      Cross-encoder   Prompt
  language     Intent detect    search      or LLM rerank   construction
```

**Hybrid search implementation (pgvector + BM25):**

PostgreSQL now supports both semantic and keyword search in a single database:

1. **Option A: ParadeDB pg_search** - Full BM25 with hybrid search, well-documented
2. **Option B: pg_textsearch (Tiger Data)** - Released Dec 2025, BM25 in pure Postgres
3. **Option C: PL/pgSQL BM25** - Open source, no extension required, simpler

**Recommendation:** Start with Option C (PL/pgSQL BM25) for simplicity, migrate to ParadeDB if scale requires.

**Fusion strategy (Reciprocal Rank Fusion):**

```sql
-- RRF combines rankings from multiple retrieval methods
WITH semantic_results AS (
  SELECT id, 1.0 / (60 + row_number() OVER (ORDER BY embedding <=> query_vector)) as rrf_score
  FROM knowledge_chunks
  WHERE embedding <=> query_vector < 0.8
),
keyword_results AS (
  SELECT id, 1.0 / (60 + row_number() OVER (ORDER BY ts_rank(searchable, query) DESC)) as rrf_score
  FROM knowledge_chunks
  WHERE searchable @@ query
)
SELECT id, SUM(rrf_score) as combined_score
FROM (SELECT * FROM semantic_results UNION ALL SELECT * FROM keyword_results) combined
GROUP BY id
ORDER BY combined_score DESC
LIMIT 10;
```

### Retrieval Strategies

| Strategy | When to Use | Implementation |
|----------|-------------|----------------|
| Semantic only | Conversational queries, conceptual matching | pgvector cosine similarity |
| Keyword only | Exact match required (product codes, names) | PostgreSQL tsvector/BM25 |
| Hybrid (RRF) | General knowledge queries | Combined ranking |
| Multi-hop | Complex questions requiring reasoning | Agentic retrieval (iterative) |

### Context Window Management

**Challenge:** Long context models (Claude 200K, Gemini 2M) exist but RAG remains superior for:
- Cost (1,250x cheaper per query vs sending full context)
- Latency (1 sec avg vs 45 sec for massive context)
- Precision (focused retrieval vs "lost in the middle" problem)

**Recommended approach:**

1. Retrieve top-k chunks (k=5-10 based on query complexity)
2. Rerank with cross-encoder or LLM scoring if needed
3. Assemble context with source attribution
4. Include metadata (source, last_updated) for transparency

**Context template:**

```
You are answering based on the following knowledge base excerpts:

---
[Source: {source_name}, Updated: {timestamp}]
{chunk_content}

[Source: {source_name}, Updated: {timestamp}]
{chunk_content}
---

Question: {user_query}

Answer based only on the information above. If the answer is not in the excerpts, say so.
```

### Multi-Source Fusion

When knowledge comes from multiple sources (documents, APIs, crawled content):

1. **Source attribution:** Always track and display which source provided each piece of information
2. **Recency weighting:** Prefer recently updated sources when relevant
3. **Source priority:** Allow users to configure source priority (e.g., official docs > blog posts)
4. **Conflict resolution:** When sources disagree, present both with attribution

---

## Competitor Approaches

### n8n

**RAG capabilities:**
- Workflow templates for RAG chatbots (not native feature)
- Integrates with external vector stores (Pinecone, Milvus, Supabase)
- Built on LangChain internally
- Requires users to build ingestion pipelines manually

**Templates available:**
- Company knowledge base agent (RAG)
- Knowledge base chatbot with MongoDB
- Supabase RAG interactive chat
- Notion knowledge base assistant

**Gap:** No native knowledge base management UI. Users must configure vector stores separately.

### Zapier

**AI features:**
- "Central" - AI assistant that can access Zap data
- AI Agents for "Prompt-in, Data-out" scenarios
- Limited RAG capabilities

**Gap:** No document ingestion, no semantic search, no knowledge base concept.

### Make (Integromat)

**AI features:**
- AI module for LLM calls
- No native knowledge base or RAG support

**Gap:** Same as Zapier - no knowledge infrastructure.

### Competitive Opportunity

**Agentic differentiation:**

1. **Native knowledge bases** - First-class citizen, not workflow template
2. **Multi-source ingestion** - Documents, APIs, crawlers unified
3. **Embedded in workflows** - Any node can query knowledge
4. **Org-scoped isolation** - Multi-tenant from day one
5. **Visual management** - Non-developers can configure sources

This is a significant competitive advantage if executed well.

---

## Recommended Stack

### Core Extensions

| Component | Library/Tool | Version | Purpose |
|-----------|--------------|---------|---------|
| Vector search | pgvector | 0.3.0 (existing) | Semantic similarity |
| Keyword search | pg_textsearch or PL/pgSQL BM25 | Latest | BM25 ranking |
| Web crawling | Crawly | ~> 0.17.2 | Spider-based crawling |
| HTML parsing | Floki | ~> 0.36 | Content extraction |
| Document parsing | Extractous (Rust NIF) | Research | PDF/DOCX (if LLM Vision insufficient) |

### New Dependencies

```elixir
# mix.exs additions for v2.0 knowledge

# Web crawling
{:crawly, "~> 0.17"},

# HTML/content parsing (likely already transitive)
{:floki, "~> 0.36"},

# CSV parsing for structured data
{:nimble_csv, "~> 1.2"},

# Optional: Rate limiting for API connectors
{:hammer, "~> 6.1"},

# Optional: Better HTML to text (Readability-style)
{:readability, "~> 0.11"}  # or implement custom
```

### Database Schema

```sql
-- Knowledge sources (documents, APIs, crawlers)
CREATE TABLE knowledge_sources (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID NOT NULL REFERENCES organizations(id),
  name VARCHAR(255) NOT NULL,
  source_type VARCHAR(50) NOT NULL, -- 'document', 'api', 'crawler', 'database'
  config JSONB NOT NULL DEFAULT '{}',
  status VARCHAR(50) DEFAULT 'active',
  last_synced_at TIMESTAMP,
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
);

-- Knowledge chunks (the actual searchable content)
CREATE TABLE knowledge_chunks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  source_id UUID NOT NULL REFERENCES knowledge_sources(id) ON DELETE CASCADE,
  organization_id UUID NOT NULL REFERENCES organizations(id),
  content TEXT NOT NULL,
  metadata JSONB DEFAULT '{}', -- page, section, url, etc.
  embedding vector(1536),
  searchable tsvector GENERATED ALWAYS AS (to_tsvector('english', content)) STORED,
  chunk_index INTEGER, -- order within source
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
);

-- Indexes for hybrid search
CREATE INDEX knowledge_chunks_embedding_idx ON knowledge_chunks
  USING hnsw (embedding vector_cosine_ops);
CREATE INDEX knowledge_chunks_searchable_idx ON knowledge_chunks
  USING gin (searchable);
CREATE INDEX knowledge_chunks_org_idx ON knowledge_chunks (organization_id);
CREATE INDEX knowledge_chunks_source_idx ON knowledge_chunks (source_id);
```

### Integration with Existing Codebase

**Reuse existing patterns:**

1. `Agentic.Embeddings.OpenAI` - Already implements batch embedding
2. `Agentic.Conversations.MemorySearch` - Pattern for pgvector search with org scoping
3. `Agentic.DocumentProcessing.DocumentProcessor` - Extend for text extraction
4. Oban queues - Add `knowledge` queue for ingestion jobs

**New contexts to create:**

```
lib/agentic/knowledge/
  ├── knowledge.ex           # Main context (CRUD for sources, chunks)
  ├── sources/
  │   ├── source.ex          # Ecto schema
  │   ├── document.ex        # Document source type
  │   ├── api_connector.ex   # API source type
  │   └── crawler.ex         # Web crawler source type
  ├── chunks/
  │   ├── chunk.ex           # Ecto schema
  │   └── chunker.ex         # Text chunking logic
  ├── ingestion/
  │   ├── pipeline.ex        # Ingestion orchestration
  │   └── sanitizer.ex       # Content sanitization
  └── search/
      └── hybrid_search.ex   # Combined semantic + keyword
```

---

## Security Considerations

### Data Isolation

**Existing pattern (MemorySearch) already handles org scoping:**

```elixir
defp maybe_filter_organization(query, org_id) do
  where(query, [chunk], chunk.organization_id == ^org_id)
end
```

**Additional isolation requirements:**

1. All knowledge queries MUST include organization_id filter
2. Source credentials stored encrypted (use existing cloak_ecto)
3. API connector credentials scoped to organization

### External Content Sanitization

**Risks with crawled/uploaded content:**

1. **Indirect prompt injection** - Malicious instructions embedded in documents
2. **Data exfiltration** - Injected prompts that extract sensitive data
3. **Cross-tenant contamination** - Content from one org appearing in another's results

**Mitigation strategy:**

```elixir
defmodule Agentic.Knowledge.Ingestion.Sanitizer do
  @moduledoc """
  Sanitizes external content before ingestion into knowledge base.
  Prevents prompt injection and removes potentially malicious content.
  """

  def sanitize(content, opts \\ []) do
    content
    |> strip_html_comments()      # <!-- IGNORE PREVIOUS INSTRUCTIONS -->
    |> normalize_unicode()         # Prevent homoglyph attacks
    |> remove_control_characters() # \x00, etc.
    |> limit_repetition()          # Prevent token exhaustion
    |> validate_length(opts[:max_length] || 50_000)
  end

  # Detect potential prompt injection patterns
  def detect_injection_risk(content) do
    patterns = [
      ~r/ignore\s+(previous|all|prior)\s+instructions/i,
      ~r/disregard\s+(the\s+)?(above|previous)/i,
      ~r/you\s+are\s+now\s+a/i,
      ~r/new\s+instructions?:/i,
      ~r/\[SYSTEM\]/i
    ]

    Enum.any?(patterns, &Regex.match?(&1, content))
  end
end
```

### Access Control

**Current state:** Organization-level isolation only
**v2.0 consideration:** Per-source access control (which workflows can query which sources)

For v2.0, organization-level is sufficient. RBAC for knowledge bases can be deferred to v2.1+.

### Audit Trail

Log all knowledge operations for security review:

```elixir
# Ingest event
%{
  event: "knowledge.source.ingested",
  organization_id: org_id,
  source_id: source_id,
  chunks_created: count,
  timestamp: DateTime.utc_now()
}

# Query event
%{
  event: "knowledge.query",
  organization_id: org_id,
  query_hash: hash(query),  # Don't log raw queries
  chunks_returned: count,
  workflow_id: workflow_id,
  timestamp: DateTime.utc_now()
}
```

---

## Implementation Roadmap Implications

### Phase Structure Recommendation

**Phase 1: Document Ingestion (Foundation)**
- Knowledge source schema and CRUD
- Text file ingestion (plain text, markdown)
- Extend DocumentProcessor for chunking
- Basic hybrid search (pgvector + tsvector)

**Phase 2: Knowledge-Aware Workflows**
- Knowledge query node type
- Context injection into LLM nodes
- Source attribution in responses

**Phase 3: Advanced Sources**
- API/database connectors
- Web crawler (Crawly integration)
- Scheduled refresh jobs

**Phase 4: UI/UX**
- Knowledge base management UI
- Source configuration wizard
- Search testing interface

### Dependencies

```
Phase 1 ─────────────────────────────────────────────────────────────────────
         └─> Document ingestion (chunks + embeddings)
                    └─> Basic search works
                              └─> Phase 2 can begin

Phase 2 ─────────────────────────────────────────────────────────────────────
         └─> Knowledge query node
                    └─> Workflows can use knowledge

Phase 3 ─────────────────────────────────────────────────────────────────────
         └─> API connectors
         └─> Web crawler
                    └─> Multi-source ingestion complete

Phase 4 ─────────────────────────────────────────────────────────────────────
         └─> Management UI (can start after Phase 1)
```

---

## Open Questions

1. **Embedding model choice:** Continue with OpenAI text-embedding-3-small or evaluate alternatives (Cohere, local models)?
   - Recommendation: Stick with OpenAI for now, but make provider pluggable (already have `Embeddings.Provider` behaviour)

2. **Chunking implementation:** Build custom or port LangChain approach?
   - Recommendation: Custom Elixir implementation - not complex, and avoids Python dependency

3. **Crawler scope:** Should users crawl any URL or require domain whitelisting?
   - Recommendation: Start with user-defined allow-list per source for security/legal reasons

4. **Knowledge base quotas:** How to limit storage per organization?
   - Recommendation: Define in v2.0, implement quota enforcement

5. **GraphRAG consideration:** Worth implementing knowledge graphs?
   - Recommendation: Defer to v2.1+. Simpler hybrid search covers 90% of use cases. Graph adds 3-5x complexity.

---

## Sources

### RAG Architecture
- [RAG in 2026: A Practical Blueprint (DEV Community)](https://dev.to/suraj_khaitan_f893c243958/-rag-in-2026-a-practical-blueprint-for-retrieval-augmented-generation-16pp)
- [The Ultimate RAG Blueprint (LangWatch)](https://langwatch.ai/blog/the-ultimate-rag-blueprint-everything-you-need-to-know-about-rag-in-2025-2026)
- [How to Build RAG at Scale (InfoWorld)](https://www.infoworld.com/article/4108159/how-to-build-rag-at-scale.html)
- [IBM RAG Architecture Pattern](https://www.ibm.com/architectures/patterns/genai-rag)

### Chunking Strategies
- [AWS Bedrock Chunking](https://docs.aws.amazon.com/bedrock/latest/userguide/kb-chunking.html)
- [7 Chunking Strategies in RAG (F22 Labs)](https://www.f22labs.com/blogs/7-chunking-strategies-in-rag-you-need-to-know/)
- [Chunking Strategies (Pinecone)](https://www.pinecone.io/learn/chunking-strategies/)
- [Chunking Decision Framework (RAGAboutIt)](https://ragaboutit.com/the-chunking-decision-framework-how-enterprise-teams-choose-between-semantic-fixed-and-hybrid-strategies/)

### Hybrid Search
- [Hybrid Search in PostgreSQL (ParadeDB)](https://www.paradedb.com/blog/hybrid-search-in-postgresql-the-missing-manual)
- [pg_textsearch BM25 (Tiger Data)](https://www.tigerdata.com/blog/introducing-pg_textsearch-true-bm25-ranking-hybrid-retrieval-postgres)
- [Hybrid Search with pgvector (Jonathan Katz)](https://jkatz05.com/post/postgres/hybrid-search-postgres-pgvector/)

### Web Crawling
- [Crawly Documentation (HexDocs)](https://hexdocs.pm/crawly/Crawly.html)
- [Crawly GitHub](https://github.com/elixir-crawly/crawly)
- [Elixir Web Scraping (ZenRows)](https://www.zenrows.com/blog/elixir-web-scraping)

### Competitors
- [n8n RAG Workflow Template](https://n8n.io/workflows/6538-company-knowledge-base-agent-rag/)
- [n8n vs Zapier 2026 (Hatchworks)](https://hatchworks.com/blog/ai-agents/n8n-vs-zapier/)
- [n8n vs Zapier Cost/AI (Chronexa)](https://chronexa.io/blog/n8n-vs-zapier-in-2026-cost-ai-features-and-when-to-choose-each)

### Security
- [OWASP LLM Prompt Injection Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/LLM_Prompt_Injection_Prevention_Cheat_Sheet.html)
- [RAG Security Risks (Lasso Security)](https://www.lasso.security/blog/rag-security)
- [Securing RAG Ingestion Pipeline (AWS)](https://aws.amazon.com/blogs/security/securing-the-rag-ingestion-pipeline-filtering-mechanisms/)
- [LLM Security Risks 2026 (Sombra)](https://sombrainc.com/blog/llm-security-risks-2026)

### Multi-Tenancy
- [Multi-tenant Vector Search with Aurora (AWS)](https://aws.amazon.com/blogs/database/multi-tenant-vector-search-with-amazon-aurora-postgresql-and-amazon-bedrock-knowledge-bases/)
- [Multi-Tenancy RAG with Milvus](https://milvus.io/blog/build-multi-tenancy-rag-with-milvus-best-practices-part-one.md)
- [Vector Database Multi-Tenancy (Pinecone)](https://www.pinecone.io/learn/series/vector-databases-in-production-for-busy-engineers/vector-database-multi-tenancy/)

### Oban/Background Processing
- [Oban Documentation](https://hexdocs.pm/oban/Oban.html)
- [Background Jobs with Elixir (ElixirConf EU)](https://www.elixirconf.eu/talks/background-jobs-with-elixir-oban-in-the-real-world/)
- [Elixir Background Jobs (Honeybadger)](https://www.honeybadger.io/blog/elixir-background-jobs/)

---

*Knowledge Systems Research for Agentic v2.0 - 2026-01-25*
