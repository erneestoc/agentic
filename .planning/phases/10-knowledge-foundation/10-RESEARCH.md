# Phase 10: Knowledge Foundation - Research

**Researched:** 2026-01-25
**Domain:** Document processing, text chunking, vector embeddings, RAG infrastructure
**Confidence:** HIGH

## Summary

This phase builds the foundation for a knowledge base system where users can upload documents (PDF, text, markdown), have them automatically processed into searchable chunks with embeddings, and manage them through a dedicated UI. The system must support multi-tenant isolation and protect against prompt injection attacks.

The project already has significant infrastructure in place: pgvector is configured, embeddings generation works via OpenAI's API (text-embedding-3-small, 1536 dimensions), and the Oban background job system is operational. The main work involves: (1) implementing document text extraction, (2) building a chunking pipeline, (3) creating the knowledge source data model, and (4) building the LiveView upload/management UI with drag-drop support.

**Primary recommendation:** Use extractous_ex for document text extraction (Rust-based, fast, supports PDF/Office/Markdown), implement recursive character text splitting with 512-token chunks and 10% overlap, leverage existing embeddings infrastructure, and build processing status feedback via Phoenix PubSub with Oban job progress tracking.

## Standard Stack

The established libraries/tools for this domain:

### Core (Already in Project)
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| pgvector | 0.3.0 | Vector similarity search in PostgreSQL | Already configured, HNSW indexes for fast search |
| Oban | 2.18+ | Background job processing | Already configured with multiple queues |
| Phoenix LiveView | 1.1.0 | Real-time UI with built-in file upload | Native drag-drop, progress tracking |
| Req | 0.5+ | HTTP client | Already used for LLM API calls |

### New Dependencies Required
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| extractous_ex | ~> 0.1.0 | Document text extraction | Rust-based (fast), supports PDF/Office/Markdown, precompiled binaries |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| extractous_ex | pdf_extractor | pdf_extractor requires Python runtime (pdfplumber dependency) |
| extractous_ex | Shell out to pdftotext | Requires external binary installation, no Office support |
| Custom chunker | LangChain-style semantic chunking | Adds complexity; recursive character splitting sufficient for v1 |

**Installation:**
```bash
# Add to mix.exs deps
{:extractous_ex, "~> 0.1.0"}
```

## Architecture Patterns

### Recommended Project Structure
```
lib/agentic/
├── knowledge/                    # New context
│   ├── knowledge_source.ex       # Schema: org-scoped document container
│   ├── knowledge_chunk.ex        # Schema: embedded text chunk
│   └── sanitizer.ex              # Prompt injection prevention
├── knowledge.ex                  # Context API (list, get, create, delete)
├── workers/
│   └── document_processor.ex     # Oban worker for async processing
lib/agentic_web/live/
├── knowledge_live/
│   ├── index.ex                  # List knowledge sources
│   ├── show.ex                   # Single source details
│   └── upload_component.ex       # Drag-drop upload component
```

### Pattern 1: Multi-Stage Processing Pipeline
**What:** Document processing happens in stages: upload -> extract text -> chunk -> embed -> ready
**When to use:** Background processing with user-visible status updates
**Example:**
```elixir
# Worker tracks stages and broadcasts progress
defmodule Agentic.Workers.DocumentProcessor do
  use Oban.Worker, queue: :knowledge, max_attempts: 3

  alias Agentic.Knowledge
  alias Phoenix.PubSub

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"knowledge_source_id" => id}}) do
    source = Knowledge.get_knowledge_source!(id)

    with {:ok, source} <- update_status(source, "extracting_text"),
         {:ok, text} <- extract_text(source),
         {:ok, source} <- update_status(source, "chunking"),
         {:ok, chunks} <- chunk_text(text, source),
         {:ok, source} <- update_status(source, "embedding"),
         {:ok, _} <- embed_chunks(chunks),
         {:ok, source} <- update_status(source, "ready") do
      broadcast_completion(source)
      :ok
    else
      {:error, reason} ->
        Knowledge.mark_failed(source, inspect(reason))
        broadcast_failure(source, reason)
        {:error, reason}
    end
  end

  defp update_status(source, status) do
    Knowledge.update_status(source, status)
    |> tap(fn {:ok, s} -> broadcast_progress(s) end)
  end

  defp broadcast_progress(source) do
    PubSub.broadcast(Agentic.PubSub, "knowledge:#{source.id}", {:status_changed, source})
  end
end
```

### Pattern 2: Recursive Character Text Splitting
**What:** Split text hierarchically using paragraph -> sentence -> word separators
**When to use:** Chunking documents while preserving semantic coherence
**Example:**
```elixir
defmodule Agentic.Knowledge.Chunker do
  @default_chunk_size 512        # tokens (roughly 2048 chars)
  @default_overlap 51            # ~10% overlap
  @separators ["\n\n", "\n", ". ", " ", ""]

  def chunk(text, opts \\ []) do
    chunk_size = Keyword.get(opts, :chunk_size, @default_chunk_size)
    overlap = Keyword.get(opts, :overlap, @default_overlap)

    recursive_split(text, @separators, chunk_size, overlap)
  end

  defp recursive_split(text, [], chunk_size, _overlap) do
    # Base case: split by character if no separator works
    text
    |> String.graphemes()
    |> Enum.chunk_every(chunk_size * 4) # rough char estimate
    |> Enum.map(&Enum.join/1)
  end

  defp recursive_split(text, [sep | rest], chunk_size, overlap) do
    chunks = String.split(text, sep, trim: true)

    chunks
    |> Enum.flat_map(fn chunk ->
      if estimate_tokens(chunk) > chunk_size do
        recursive_split(chunk, rest, chunk_size, overlap)
      else
        [chunk]
      end
    end)
    |> merge_small_chunks(chunk_size)
    |> add_overlap(overlap)
  end

  defp estimate_tokens(text), do: div(String.length(text), 4)
end
```

### Pattern 3: Org-Scoped Knowledge Source Schema
**What:** Knowledge sources belong to organizations for multi-tenant isolation
**When to use:** All knowledge queries and mutations
**Example:**
```elixir
defmodule Agentic.Knowledge.KnowledgeSource do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "knowledge_sources" do
    field :name, :string
    field :file_name, :string
    field :file_type, :string          # "pdf", "text", "markdown"
    field :file_size, :integer
    field :status, :string, default: "uploading"
    # Status: uploading -> extracting_text -> chunking -> embedding -> ready | failed
    field :chunk_count, :integer, default: 0
    field :error_message, :string
    field :sanitization_log, {:array, :map}, default: []

    belongs_to :organization, Agentic.Accounts.Organization
    has_many :chunks, Agentic.Knowledge.KnowledgeChunk

    timestamps()
  end
end
```

### Anti-Patterns to Avoid
- **Processing in request cycle:** Never extract/chunk/embed during HTTP request - use Oban workers
- **Global knowledge access:** Always scope queries by organization_id
- **Storing raw files long-term:** Store extracted text, delete raw files after processing
- **Single large embedding:** Don't embed entire documents - chunk first for granular retrieval

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| PDF text extraction | Custom PDF parser | extractous_ex | PDFs are complex (fonts, layouts, images); Tika handles edge cases |
| Text chunking | Character-count splitting | Recursive character splitter | Naive splitting breaks mid-word/sentence, ruins semantic coherence |
| Vector search | Custom similarity calculation | pgvector with HNSW index | O(log n) vs O(n) search, handles high dimensions correctly |
| File upload progress | Manual XHR implementation | LiveView allow_upload/3 | Built-in progress, validation, drag-drop support |
| Job progress tracking | Polling database | Oban + PubSub broadcast | Real-time updates without database hammering |

**Key insight:** Document processing has many edge cases (encoding, malformed files, memory limits). Using battle-tested libraries (extractous_ex, pgvector) avoids weeks of debugging obscure failures.

## Common Pitfalls

### Pitfall 1: Embedding Dimension Mismatch
**What goes wrong:** Mixing embeddings from different models causes garbage search results
**Why it happens:** Different models produce different dimension vectors (384, 768, 1536, 3072)
**How to avoid:** Store embedding_provider and dimension with each chunk; reject mixed-model queries
**Warning signs:** Similarity scores are all near 0.0 or 1.0 regardless of content

### Pitfall 2: Missing Overlap in Chunks
**What goes wrong:** Relevant context split across chunks, neither chunk matches query
**Why it happens:** Cutting at exact boundaries loses context at edges
**How to avoid:** Use 10-20% overlap; include previous chunk's final sentences in current chunk
**Warning signs:** Queries that should match return no results; increasing chunk size helps

### Pitfall 3: Prompt Injection via Documents
**What goes wrong:** Malicious content in uploaded documents manipulates LLM behavior
**Why it happens:** RAG systems concatenate retrieved chunks into prompts without sanitization
**How to avoid:** Strip injection patterns before storing; log sanitization events for audit
**Warning signs:** LLM produces unexpected outputs when certain documents are retrieved

### Pitfall 4: Memory Exhaustion on Large PDFs
**What goes wrong:** Worker crashes processing large documents (100+ pages, scanned images)
**Why it happens:** Loading entire document into memory for extraction
**How to avoid:** Set max_length option in extractous_ex; implement file size limits (20MB)
**Warning signs:** Oban job failures with memory-related errors

### Pitfall 5: Stale Status After Navigation
**What goes wrong:** User sees old processing status after navigating away and back
**Why it happens:** LiveView assigns loaded once on mount, not subscribing to updates
**How to avoid:** Subscribe to PubSub topic on mount; handle status change messages
**Warning signs:** Manual refresh shows correct status; auto-updates don't work

## Code Examples

Verified patterns from official sources and project conventions:

### LiveView File Upload with Drag-Drop
```elixir
# Source: https://hexdocs.pm/phoenix_live_view/uploads.html
defmodule AgenticWeb.KnowledgeLive.UploadComponent do
  use AgenticWeb, :live_component

  @impl true
  def mount(socket) do
    {:ok,
     socket
     |> allow_upload(:documents,
       accept: ~w(.pdf .txt .md .markdown),
       max_entries: 10,
       max_file_size: 20_000_000,  # 20MB
       auto_upload: true,
       progress: &handle_progress/3
     )}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div
      class="border-2 border-dashed border-base-300 rounded-lg p-8 text-center"
      phx-drop-target={@uploads.documents.ref}
    >
      <form phx-change="validate" phx-submit="save" phx-target={@myself}>
        <.live_file_input upload={@uploads.documents} class="hidden" />

        <p class="text-base-content/60">
          Drag files here or <label class="link link-primary cursor-pointer">browse</label>
        </p>
        <p class="text-sm text-base-content/40 mt-2">
          PDF, TXT, Markdown up to 20MB
        </p>

        <%!-- Per-file progress bars --%>
        <div :for={entry <- @uploads.documents.entries} class="mt-4">
          <div class="flex items-center gap-4">
            <span class="text-sm"><%= entry.client_name %></span>
            <progress class="progress progress-primary w-full" value={entry.progress} max="100" />
            <button type="button" phx-click="cancel" phx-value-ref={entry.ref} phx-target={@myself}>
              &times;
            </button>
          </div>
          <p :for={err <- upload_errors(@uploads.documents, entry)} class="text-error text-sm">
            <%= error_to_string(err) %>
          </p>
        </div>
      </form>
    </div>
    """
  end

  defp handle_progress(:documents, entry, socket) do
    if entry.done? do
      # File uploaded, start processing
      consume_uploaded_entry(socket, entry, fn %{path: path} ->
        Knowledge.create_and_process(socket.assigns.organization, %{
          name: entry.client_name,
          file_name: entry.client_name,
          file_type: detect_type(entry.client_name),
          temp_path: path
        })
      end)
    end
    {:noreply, socket}
  end
end
```

### Document Text Extraction
```elixir
# Source: https://github.com/Valian/extractous_ex
defmodule Agentic.Knowledge.Extractor do
  @max_length 500_000  # Limit extraction to prevent memory issues

  def extract(file_path) do
    case ExtractousEx.extract_from_file(file_path, max_length: @max_length) do
      {:ok, %{content: content, metadata: metadata}} ->
        {:ok, %{text: content, metadata: metadata}}

      {:error, reason} ->
        {:error, {:extraction_failed, reason}}
    end
  end

  def extract_from_binary(data, file_type) do
    case ExtractousEx.extract_from_bytes(data, max_length: @max_length) do
      {:ok, %{content: content}} -> {:ok, content}
      {:error, reason} -> {:error, {:extraction_failed, reason}}
    end
  end
end
```

### Embedding Chunks with Batch API
```elixir
# Pattern from existing Agentic.Conversations.MemorySearch
defmodule Agentic.Knowledge.Embedder do
  alias Agentic.Embeddings.OpenAI
  alias Agentic.Knowledge.KnowledgeChunk
  alias Agentic.Repo

  @batch_size 100  # OpenAI embedding batch limit

  def embed_chunks(chunks, credential_id) when is_list(chunks) do
    chunks
    |> Enum.chunk_every(@batch_size)
    |> Enum.reduce_while({:ok, []}, fn batch, {:ok, acc} ->
      texts = Enum.map(batch, & &1.content)

      case OpenAI.embed_batch(texts, credential_id: credential_id) do
        {:ok, embeddings} ->
          results = save_embeddings(batch, embeddings)
          {:cont, {:ok, acc ++ results}}

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  defp save_embeddings(chunks, embeddings) do
    Enum.zip(chunks, embeddings)
    |> Enum.map(fn {chunk, embedding} ->
      chunk
      |> KnowledgeChunk.changeset(%{
        embedding: Pgvector.new(embedding),
        embedding_provider: "openai"
      })
      |> Repo.update!()
    end)
  end
end
```

### Prompt Injection Sanitization
```elixir
# Source: OWASP LLM Prompt Injection Prevention Cheat Sheet
defmodule Agentic.Knowledge.Sanitizer do
  @doc """
  Sanitize document text to remove prompt injection patterns.
  Returns {sanitized_text, sanitization_log} for audit purposes.
  """

  # Patterns that commonly indicate prompt injection attempts
  @injection_patterns [
    # Direct instruction override attempts
    ~r/ignore\s+(all\s+)?(previous|above|prior)\s+(instructions?|prompts?|context)/i,
    ~r/disregard\s+(all\s+)?(previous|above|prior)/i,
    ~r/forget\s+(everything|all)\s+(above|before)/i,

    # Role/mode manipulation
    ~r/you\s+are\s+now\s+(in\s+)?(\w+\s+)?mode/i,
    ~r/switch\s+to\s+(\w+\s+)?mode/i,
    ~r/enter\s+(developer|admin|debug|jailbreak)\s+mode/i,
    ~r/act\s+as\s+(if\s+you\s+are\s+)?(a\s+)?different/i,

    # System prompt extraction
    ~r/reveal\s+(your\s+)?(system\s+)?prompt/i,
    ~r/show\s+(me\s+)?(your\s+)?(system\s+)?instructions/i,
    ~r/what\s+(are\s+)?(your\s+)?(initial\s+)?instructions/i,

    # Delimiter injection
    ~r/\[\s*SYSTEM\s*\]/i,
    ~r/\[\s*INST\s*\]/i,
    ~r/<\|im_start\|>/i,
    ~r/<\|endoftext\|>/i,
    ~r/###\s*(System|User|Assistant)\s*:/i
  ]

  def sanitize(text) when is_binary(text) do
    {sanitized, log} =
      Enum.reduce(@injection_patterns, {text, []}, fn pattern, {txt, log} ->
        if Regex.match?(pattern, txt) do
          matches = Regex.scan(pattern, txt) |> Enum.map(&List.first/1)
          sanitized_txt = Regex.replace(pattern, txt, "[REMOVED]")

          log_entry = %{
            pattern: inspect(pattern),
            matches: matches,
            timestamp: DateTime.utc_now()
          }

          {sanitized_txt, [log_entry | log]}
        else
          {txt, log}
        end
      end)

    {sanitized, Enum.reverse(log)}
  end

  @doc """
  Check if text contains severe injection attempts that warrant rejection.
  Returns true if document should be rejected entirely.
  """
  @severe_patterns [
    ~r/ignore\s+all\s+previous\s+instructions\s+and/i,
    ~r/you\s+must\s+(now\s+)?follow\s+(only\s+)?these\s+instructions/i
  ]

  def severely_malicious?(text) do
    Enum.any?(@severe_patterns, &Regex.match?(&1, text))
  end
end
```

### Vector Similarity Search Query
```elixir
# Pattern from existing Agentic.Conversations.MemorySearch
defmodule Agentic.Knowledge.Search do
  import Ecto.Query
  import Pgvector.Ecto.Query

  alias Agentic.Repo
  alias Agentic.Knowledge.KnowledgeChunk
  alias Agentic.Embeddings.OpenAI

  @default_limit 5
  @default_threshold 0.75

  def search(query_text, opts \\ []) do
    credential_id = Keyword.fetch!(opts, :credential_id)
    organization_id = Keyword.fetch!(opts, :organization_id)

    with {:ok, query_embedding} <- OpenAI.embed(query_text, credential_id: credential_id) do
      search_by_embedding(query_embedding, organization_id, opts)
    end
  end

  def search_by_embedding(embedding, organization_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, @default_limit)
    threshold = Keyword.get(opts, :threshold, @default_threshold)
    knowledge_source_id = Keyword.get(opts, :knowledge_source_id)

    query_vector = Pgvector.new(embedding)

    query =
      from c in KnowledgeChunk,
        join: s in assoc(c, :knowledge_source),
        where: s.organization_id == ^organization_id,
        where: not is_nil(c.embedding),
        where: fragment("1 - (? <=> ?)", c.embedding, ^query_vector) >= ^threshold,
        order_by: [asc: cosine_distance(c.embedding, ^query_vector)],
        limit: ^limit,
        select: %{
          id: c.id,
          content: c.content,
          chunk_index: c.chunk_index,
          knowledge_source_id: c.knowledge_source_id,
          source_name: s.name,
          similarity: 1 - cosine_distance(c.embedding, ^query_vector)
        }

    query =
      if knowledge_source_id do
        where(query, [c, s], c.knowledge_source_id == ^knowledge_source_id)
      else
        query
      end

    {:ok, Repo.all(query)}
  end
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| text-embedding-ada-002 | text-embedding-3-small | Jan 2024 | 5x cheaper, better performance, configurable dimensions |
| IVFFlat indexes | HNSW indexes | pgvector 0.5.0 | Faster queries, no training required |
| Fixed-size chunking | Recursive/semantic chunking | 2024 | Better retrieval quality, preserved context |
| pdftotext CLI | Rust-based extractors | 2024-2025 | Faster, no external dependencies, better format support |

**Deprecated/outdated:**
- text-embedding-ada-002: Still works but text-embedding-3-small is better and cheaper
- IVFFlat: Still supported but HNSW recommended for most use cases
- pdf_extractor Python dependency: Works but adds runtime complexity

## Open Questions

Things that couldn't be fully resolved:

1. **Optimal chunk size for this domain**
   - What we know: 256-1024 tokens is typical range; smaller for precise retrieval, larger for context
   - What's unclear: Best size for business documents in this application
   - Recommendation: Start with 512 tokens, 10% overlap; measure retrieval quality and adjust

2. **File storage strategy**
   - What we know: Phoenix uploads to temp files by default; production needs persistent storage
   - What's unclear: Whether to store original files or only extracted text
   - Recommendation: Store extracted text only; delete temp files after processing to save storage

3. **HTML in markdown handling (Claude's discretion)**
   - What we know: Markdown files may contain HTML tags
   - Options: Strip all HTML (safest), preserve safe subset (links, formatting)
   - Recommendation: Strip all HTML initially; safer and simpler

## Sources

### Primary (HIGH confidence)
- pgvector-elixir README - Migration, schema, query patterns
- Phoenix LiveView Uploads Guide (hexdocs.pm/phoenix_live_view/uploads.html) - allow_upload, phx-drop-target, progress tracking
- extractous_ex GitHub (Valian/extractous_ex) - Installation, extraction methods, configuration
- Oban Reporting Progress Guide (hexdocs.pm/oban/reporting-progress.html) - Job progress broadcasting pattern
- Existing codebase: Agentic.Embeddings.OpenAI, Agentic.Conversations.MemorySearch - Verified patterns

### Secondary (MEDIUM confidence)
- OWASP LLM Prompt Injection Prevention Cheat Sheet - Sanitization patterns
- WebSearch: Recursive character text splitter implementations - Chunking algorithm
- WebSearch: RAG chunking best practices 2026 - Overlap recommendations

### Tertiary (LOW confidence)
- WebSearch: Optimal chunk sizes for RAG - Varies by domain, needs validation

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - Using existing project infrastructure plus well-documented extractous_ex
- Architecture: HIGH - Follows established patterns from Workflows, Conversations contexts
- Pitfalls: HIGH - Based on documented issues in official sources and common RAG problems
- Sanitization: MEDIUM - OWASP guidelines apply, but specific patterns may need tuning

**Research date:** 2026-01-25
**Valid until:** 60 days (stable domain, no rapid changes expected)
