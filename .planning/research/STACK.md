# Stack Research: Agentic Capabilities Milestone

**Domain:** Agentic workflow automation platform enhancements
**Researched:** 2026-01-22
**Confidence:** MEDIUM (verified core recommendations, some newer libraries have limited production track record)

## Executive Summary

This research covers the stack additions needed for the next milestone: MCP client support, agentic AI patterns, document processing, and code execution sandboxing. The existing Elixir/Phoenix/LiveView stack is already in place and working well. These recommendations focus only on new capabilities.

**Key finding:** The Elixir ecosystem has emerging but viable options for all four research areas. MCP client libraries exist (Anubis MCP is the most active), document processing requires external services (Tesseract for local, cloud APIs for quality), and code sandboxing has multiple approaches with different security/performance tradeoffs.

---

## 1. MCP Client Implementation

### Recommended Stack

| Technology | Version | Purpose | Why Recommended | Confidence |
|------------|---------|---------|-----------------|------------|
| anubis_mcp | ~> 0.17.0 | MCP client SDK | Most actively maintained Elixir MCP implementation, supports 2025-03-26 spec, complete client/server, multiple transports | MEDIUM |

### Why Anubis MCP

[Anubis MCP](https://github.com/zoedsoupe/anubis-mcp) is a fork of the original Hermes MCP (from CloudWalk), rebranded in July 2025 when the original maintainer left CloudWalk. As of December 2025 (v0.17.0), it is the most actively maintained Elixir MCP library with 214 commits.

**Features verified:**
- Complete client and server implementations
- Multiple transports: stdio, streamable HTTP, SSE
- Tool capability support with input schema validation
- State management via frame assignments
- Licensed under MIT

**Protocol version:** Supports MCP spec 2025-03-26 (not the newest 2025-11-25 yet, but the previous stable release).

### Alternatives Considered

| Library | Version | Why Not Primary |
|---------|---------|-----------------|
| ex_mcp | 0.1.0 | Only one release (May 2025), less active development, 720 total downloads |
| mcp_ex | 0.1.0 | Supports 2025-03-26 spec, similar to ex_mcp, needs verification |
| hermes_mcp | (original) | No longer actively maintained, forked to anubis_mcp |

### Installation

```elixir
# mix.exs
defp deps do
  [
    # ... existing deps ...
    {:anubis_mcp, "~> 0.17"}
  ]
end
```

### Integration Notes

MCP client needs to:
1. Connect to MCP servers via stdio or HTTP transport
2. Discover available tools from connected servers
3. Execute tool calls and return results to the workflow
4. Handle capability negotiation per MCP spec

The existing `Req` HTTP client can handle HTTP transport. For stdio transport, Elixir's Port module handles external process communication.

### Protocol Status (2025-11-25 Spec)

The newest MCP spec (2025-11-25) adds:
- **Tasks** (experimental): Async "call-now, fetch-later" pattern
- **Authorization improvements**: Client ID Metadata Documents, Enterprise-Managed Authorization
- **Tool name normalization**: Single canonical format

Current Elixir SDKs support 2025-03-26. The 2025-11-25 features are likely coming in Q1 2026 SDK updates.

### Sources

- [MCP Specification 2025-11-25](https://modelcontextprotocol.io/specification/2025-11-25) - HIGH confidence
- [Anubis MCP GitHub](https://github.com/zoedsoupe/anubis-mcp) - HIGH confidence
- [MCP One Year Anniversary Blog](http://blog.modelcontextprotocol.io/posts/2025-11-25-first-mcp-anniversary/) - HIGH confidence
- [Elixir Forum: Anubis MCP](https://elixirforum.com/t/anubis-formerly-hermes-mcp-model-context-protocol-implementation-for-elixir/71410) - MEDIUM confidence

---

## 2. Agentic AI Patterns

### Recommended Stack

| Technology | Version | Purpose | Why Recommended | Confidence |
|------------|---------|---------|-----------------|------------|
| langchain | ~> 0.4.1 | LLM abstraction, function calling | Most mature Elixir LLM framework, supports tool use, multiple providers, active development | MEDIUM |
| ex_llm | ~> 0.8.1 | Unified LLM interface (alternative) | 13 providers, streaming, tool use, structured outputs, but lower adoption (720 downloads) | LOW |

### Pattern Recommendations

Based on [Anthropic's research on building effective agents](https://www.anthropic.com/research/building-effective-agents), implement these patterns in order of complexity:

#### Pattern 1: Tool Use (Start Here)
**What:** LLM can call predefined functions/tools
**Implementation:** Use LangChain's `Function` module to expose Elixir functions to the LLM
**Why first:** Foundation for all agentic behavior

```elixir
# Conceptual example using LangChain
function = LangChain.Function.new!(%{
  name: "search_database",
  description: "Search the database for records",
  parameters_schema: %{
    type: "object",
    properties: %{
      query: %{type: "string", description: "Search query"}
    },
    required: ["query"]
  },
  function: fn args, _context -> search_database(args["query"]) end
})
```

#### Pattern 2: Prompt Chaining
**What:** Sequential LLM calls where output feeds into next input
**Implementation:** Already supported by the workflow DAG model
**Why second:** Extends single-call patterns without full autonomy

#### Pattern 3: Routing
**What:** Classify input and route to specialized handlers
**Implementation:** `ai_classify` node + conditional edges
**Why third:** Enables specialization without complex orchestration

#### Pattern 4: Evaluator-Optimizer (Defer)
**What:** One LLM generates, another critiques
**Implementation:** Multi-node workflow with feedback loop
**Why later:** More complex, requires iteration patterns

### What NOT to Build

| Anti-Pattern | Why Avoid | Instead |
|--------------|-----------|---------|
| Complex orchestration frameworks | Anthropic: "most successful implementations weren't using complex frameworks" | Simple composable patterns |
| Unconstrained autonomy | Runaway token costs, unpredictable behavior | Bounded iterations (max_iterations=10) |
| Hidden planning | Users can't understand or debug | Transparent planning with visible reasoning |

### Memory Architecture

For conversation memory across workflow executions:

| Layer | Implementation | Storage |
|-------|---------------|---------|
| Session memory | Already exists via ConversationServer | In-memory (GenServer state) |
| Episodic memory | Persist conversation turns | PostgreSQL `conversations` table |
| Long-term memory | User preferences, learned patterns | PostgreSQL + optional vector search |

**Vector database recommendation:** If semantic search over conversation history is needed, consider:
- [Vettore](https://github.com/elchemista/vettore) - Elixir in-memory vector DB using Rust/Rustler (233K downloads, v0.4.0)
- PostgreSQL pgvector extension - Keeps data in existing DB

### LangChain vs ex_llm

| Criterion | LangChain | ex_llm |
|-----------|-----------|--------|
| Maturity | More established, 0.4.1 (Dec 2025) | Newer, 0.8.1 (Jun 2025) |
| Providers | OpenAI, Anthropic, Gemini, Ollama, xAI, Mistral, Bumblebee | 13 providers including AWS Bedrock |
| Tool use | Yes, via Function module | Yes, unified interface |
| Structured output | Via nimble_parsec | Via instructor integration |
| Downloads | Unknown (not on hex.pm main) | 720 total |
| Recommendation | **Use for tool calling and chains** | Alternative if more providers needed |

### Sources

- [Anthropic: Building Effective Agents](https://www.anthropic.com/research/building-effective-agents) - HIGH confidence
- [LangChain Hex Docs](https://hexdocs.pm/langchain/readme.html) - HIGH confidence
- [ex_llm Hex Docs](https://hexdocs.pm/ex_llm/ExLLM.html) - MEDIUM confidence
- [20 Agentic AI Workflow Patterns 2025](https://skywork.ai/blog/agentic-ai-examples-workflow-patterns-2025/) - MEDIUM confidence

---

## 3. Document Processing

### Recommended Stack

| Technology | Version | Purpose | Why Recommended | Confidence |
|------------|---------|---------|-----------------|------------|
| AWS.Textract (via aws) | 1.0.10 | Cloud OCR/PDF extraction | Production-proven, handles tables/forms, Elixir SDK exists | HIGH |
| tesseract_ocr | ~> 0.1 | Local OCR fallback | Open source, no API costs, basic text extraction | MEDIUM |

### Primary Recommendation: Amazon Textract

**Why Textract:**
- Handles complex layouts (tables, forms, multi-column)
- Extracts structured data, not just raw text
- Preserves field-value relationships in forms
- Async processing for large documents
- Already has Elixir bindings via `aws` package (1.7M+ downloads)

**API Functions via aws-elixir:**
- `AWS.Textract.detect_document_text/3` - Sync text extraction
- `AWS.Textract.start_document_text_detection/3` - Async for large docs
- `AWS.Textract.get_document_text_detection/3` - Retrieve async results
- `AWS.Textract.analyze_document/3` - Forms and tables

**Cost:** ~$1.50/1000 pages for text extraction, ~$15/1000 pages for forms/tables

### Alternative: Google Document AI or Azure Document Intelligence

If already using GCP or Azure, their document services are comparable:
- Google Document AI: Similar accuracy, good for complex layouts
- Azure Document Intelligence: Strong table extraction

Both would require custom HTTP client integration (no Elixir SDK).

### Local Fallback: Tesseract

[tesseract-ocr-elixir](https://github.com/dannnylo/tesseract-ocr-elixir) wraps Tesseract OCR:

**Limitations:**
- Last updated October 2020 (stale)
- Requires Tesseract binary installed on system
- Basic text extraction only (no table/form understanding)
- Lower accuracy on complex layouts

**When to use:**
- Cost-sensitive deployments
- Simple documents (receipts, basic text)
- Air-gapped environments without cloud access

### Installation

```elixir
# mix.exs
defp deps do
  [
    # ... existing deps ...
    {:aws, "~> 1.0"},  # For Textract
    {:tesseract_ocr, "~> 0.1"}  # For local fallback
  ]
end
```

### PDF Text Extraction (Non-OCR)

For native PDFs (not scanned images), consider:

| Library | Purpose | Notes |
|---------|---------|-------|
| pdf_to_text | Text extraction via Poppler | GPL license (copyleft), experimental |
| ex_pdf_reader | PDF parsing via Poppler | Uses system Poppler library |

**Recommendation:** For native PDFs, try text extraction first (faster, cheaper). Fall back to OCR only for scanned documents or when text extraction fails.

### Sources

- [AWS.Textract Hex Docs](https://hexdocs.pm/aws/AWS.Textract.html) - HIGH confidence
- [tesseract-ocr-elixir GitHub](https://github.com/dannnylo/tesseract-ocr-elixir) - MEDIUM confidence
- [Best OCR Software 2026](https://unstract.com/blog/best-pdf-ocr-software/) - MEDIUM confidence
- [Nanonets OCR API Benchmark](https://nanonets.com/blog/identifying-the-best-ocr-api/) - LOW confidence

---

## 4. Code Execution Sandboxing

### Recommended Stack

| Technology | Version | Purpose | Why Recommended | Confidence |
|------------|---------|---------|-----------------|------------|
| lua | ~> 0.4.0 | Lua sandbox via Luerl | Production-proven at TV Labs, 233K downloads, active maintenance, safe by default | HIGH |
| dune | ~> 0.4 | Elixir subset sandbox | Allowlist-based, resource limits, but security warnings | LOW |

### Primary Recommendation: Lua Sandbox

[tv-labs/lua](https://hex.pm/packages/lua) provides Lua execution on the BEAM via Luerl:

**Why Lua:**
- **Production-proven:** TV Labs runs this in production for customer automation scripts
- **Safe by default:** Uses `:luerl_sandbox` which restricts dangerous functions
- **No external process:** Runs directly on BEAM, no Docker/VM overhead
- **Resource limits:** CPU reduction limits enforced
- **Active development:** v0.4.0 (Dec 2025), 233K downloads

**Security model:**
- Sandboxed Lua has no access to filesystem, network, or OS
- CPU limits via max_reductions
- Memory bounded by BEAM process limits
- No way to escape to Elixir/Erlang code

**Trade-off:** Users write Lua, not Elixir. But for a non-developer audience, Lua's simplicity is actually a benefit.

### Alternative: Dune (Elixir Subset)

[Dune](https://github.com/functional-rewire/dune) allows running a restricted subset of Elixir:

**Features:**
- Allowlist-based execution
- No filesystem, network, env access
- Timeout and memory limits
- Atom exhaustion protection

**Serious Warning from maintainers:**
> "Dune cannot offer strong security guarantees. It is impossible to prove that all escape paths have been completely blocked. Avoid running it directly on a server with any sensitive access, e.g. to a database."

**Use only if:** Elixir syntax is a hard requirement and you accept the risk, or you add an additional isolation layer (Docker/Firecracker).

### External VM Sandboxes (Maximum Security)

For highest security requirements:

| Platform | Approach | Latency | When to Use |
|----------|----------|---------|-------------|
| E2B | Firecracker microVMs | ~150ms startup | Multi-tenant SaaS with untrusted code |
| Docker containers | Container isolation | ~100-150ms | Self-hosted with full isolation needs |
| Firecracker directly | Lightweight VMs | ~125ms startup | Building your own sandbox service |

**E2B Note:** No official Elixir SDK. Would require HTTP API integration via `Req`.

### Sequin's Approach (Reference)

[Sequin's Mini-Elixir](https://blog.sequinstream.com/why-we-built-mini-elixir/) evaluated multiple approaches:

| Approach | Latency | Security | Their Verdict |
|----------|---------|----------|---------------|
| AWS Lambda | 1-10ms | High | Too slow for transforms |
| Docker | 100-150us | High | Good for multi-tenant |
| WASM | 1-3ms | High | Complex integration |
| Lua | 10-100us | Medium | Good balance |
| Mini-Elixir (custom) | <10us | Medium | Best performance, most work |

**Their conclusion:** Mini-Elixir for single-tenant/local, Lambda/Docker as additional layer for multi-tenant cloud.

### Recommendation for Agentic

Given the target audience (non-developers) and the existing stack:

1. **Start with Lua sandbox** - Simplest, proven, safe enough for most use cases
2. **Lua syntax is fine** - Non-developers won't know the difference
3. **Add Docker layer later** - If multi-tenant security requirements increase
4. **Don't use Dune in production** - Maintainer warnings are serious

### Installation

```elixir
# mix.exs
defp deps do
  [
    # ... existing deps ...
    {:lua, "~> 0.4"}  # Lua sandbox
  ]
end
```

### Sources

- [lua on Hex.pm](https://hex.pm/packages/lua) - HIGH confidence
- [TV Labs Lua Blog](https://davelucia.com/blog/lua-elixir) - HIGH confidence
- [Sequin Mini-Elixir Blog](https://blog.sequinstream.com/why-we-built-mini-elixir/) - HIGH confidence
- [Dune GitHub](https://github.com/functional-rewire/dune) - HIGH confidence (for the warnings)
- [E2B Documentation](https://e2b.dev/docs) - MEDIUM confidence

---

## Complete Dependency List

### New Dependencies (mix.exs additions)

```elixir
defp deps do
  [
    # ... existing deps ...

    # MCP Client
    {:anubis_mcp, "~> 0.17"},

    # LLM Abstraction (choose one)
    {:langchain, "~> 0.4.1"},
    # OR {:ex_llm, "~> 0.8"},

    # Document Processing
    {:aws, "~> 1.0"},           # For Textract
    {:tesseract_ocr, "~> 0.1"}, # Local fallback (optional)

    # Code Sandboxing
    {:lua, "~> 0.4"}
  ]
end
```

### System Dependencies

| Dependency | Required For | Installation |
|------------|--------------|--------------|
| Tesseract OCR | tesseract_ocr | `brew install tesseract` (macOS) |
| Poppler | pdf_to_text (if used) | `brew install poppler` (macOS) |

### AWS Configuration

For Textract, configure AWS credentials:

```elixir
# config/runtime.exs
config :ex_aws,
  access_key_id: System.get_env("AWS_ACCESS_KEY_ID"),
  secret_access_key: System.get_env("AWS_SECRET_ACCESS_KEY"),
  region: System.get_env("AWS_REGION", "us-east-1")
```

---

## What NOT to Use

| Avoid | Why | Use Instead |
|-------|-----|-------------|
| Dune in production | Maintainer explicitly warns about security | Lua sandbox |
| tesseract_ocr alone for complex docs | Poor accuracy on tables/forms | AWS Textract |
| ex_mcp (0.1.0) | Single release, low adoption | anubis_mcp |
| Custom MCP implementation | Protocol is complex, SDKs exist | anubis_mcp |
| Building custom Elixir interpreter | Months of work, security pitfalls | Lua sandbox |
| OpenAI Agents SDK patterns | Python-specific, not Elixir idiomatic | LangChain + custom |

---

## Version Compatibility

| Package | Compatible Elixir | Compatible OTP | Notes |
|---------|-------------------|----------------|-------|
| anubis_mcp | ~> 1.15 (assumed) | 25+ | Check hex.pm for exact |
| langchain | ~> 1.14+ | 24+ | Uses nimble_parsec |
| lua | ~> 1.14+ | 24+ | Uses Luerl 1.2+ |
| aws | ~> 1.11+ | 22+ | Mature, wide compat |

**Current project:** Elixir ~> 1.15 (from mix.exs) - all recommended packages should be compatible.

---

## Confidence Summary

| Area | Confidence | Reason |
|------|------------|--------|
| MCP Client | MEDIUM | Libraries exist and are maintained, but relatively new ecosystem |
| Agentic Patterns | HIGH | Anthropic research is authoritative, LangChain is mature |
| Document Processing | HIGH | AWS Textract is production-proven, Elixir SDK mature |
| Code Sandboxing | HIGH | Lua sandbox proven at TV Labs, clear security model |
| Overall | MEDIUM | MCP ecosystem is the riskiest area; others are solid |

---

*Stack research for: Agentic Capabilities Milestone*
*Researched: 2026-01-22*
