# Project Research Summary

**Project:** Agentic Workflow Automation Platform
**Domain:** AI-powered workflow automation SaaS
**Researched:** 2026-01-22
**Confidence:** MEDIUM

## Executive Summary

This research synthesizes findings for enhancing an existing Elixir/Phoenix workflow automation platform with agentic AI capabilities, MCP client integration, document processing, and secure code execution. The product sits at the intersection of traditional workflow automation (Zapier/n8n) and AI agent platforms (Langflow/Flowise), targeting non-developers who need AI-native automation without coding.

The recommended approach leverages the existing DAG-based workflow engine, GenStateMachine conversation patterns, and Oban background processing as strong foundations. New capabilities layer on cleanly: Anubis MCP for external tool integration, Lua sandbox for safe code execution, AWS Textract for document processing, and LangChain for LLM abstraction. The architecture follows Anthropic's recommendation of simple composable patterns over complex frameworks, implementing ReAct-style agentic loops with hard limits to prevent runaway costs.

Key risks center on security and cost control. MCP tool name collisions, prompt injection via external data, and expression evaluation vulnerabilities represent critical attack surfaces. Agentic loop runaway threatens operational viability with unbounded API costs. The existing codebase has silent credential decryption failures and incomplete graph traversal logic that must be hardened before adding agentic features. Each risk has clear mitigation strategies that must be implemented in the appropriate phase.

## Key Findings

### Recommended Stack

The Elixir ecosystem provides viable options for all enhancement areas, though the MCP client space is relatively young. Existing infrastructure (Phoenix, LiveView, Oban, PostgreSQL) is sound and requires minimal changes.

**Core technologies:**
- **Anubis MCP (~> 0.17)**: MCP client SDK for external tool integration — most actively maintained Elixir implementation, supports 2025-03-26 spec, multiple transports (stdio/HTTP/SSE)
- **LangChain (~> 0.4.1)**: LLM abstraction and function calling — mature framework supporting multiple providers (Anthropic, OpenAI, Gemini, Ollama), proven tool use patterns
- **AWS Textract (via aws ~> 1.0)**: Cloud document processing — production-proven OCR/PDF extraction with table/form understanding, Elixir SDK exists with 1.7M+ downloads
- **Lua sandbox (~> 0.4)**: Safe code execution via Luerl — production-proven at TV Labs, 233K downloads, runs on BEAM without external processes, safe by default with resource limits
- **PostgreSQL pgvector**: Vector embeddings for semantic memory — keeps data in existing database, avoids external vector DB dependency

**Critical version notes:**
- Current MCP SDKs support spec 2025-03-26; newest 2025-11-25 features (tasks, enhanced auth) likely arriving Q1 2026
- All packages compatible with existing Elixir ~> 1.15 requirement

### Expected Features

Research reveals a feature landscape where AI-native capabilities are differentiators but traditional workflow fundamentals remain table stakes.

**Must have (table stakes):**
- Visual drag-and-drop workflow builder (existing, baseline)
- Multi-step workflows with conditional branching (exists, needs edge evaluation)
- Execution history and logs (basic exists, needs visibility improvements)
- Credential/secret management (exists with encryption, needs hardening)
- Error handling and retry logic (basic exists, needs configurable retries)
- Workflow templates/examples (missing, critical for onboarding)
- Test mode / dry run (missing, users fear breaking production)
- Loop/iteration support (planned, requires parse_json node)
- Data transformation nodes (parse_json, merge, switch — planned)

**Should have (competitive differentiators):**
- Native LLM nodes with conversation memory (existing, major strength)
- MCP client support for external tools (planned, unique when shipping)
- Agentic decision-making with ReAct patterns (partially implemented)
- RAG/knowledge integration for document Q&A (not implemented, high value)
- AI-powered workflow builder (describe in plain English, get flow)
- Human-in-the-loop approvals (missing, critical for enterprise)
- Prompt templates with variable injection (improves LLM usability)
- LLM cost tracking and budgets (deferred v2, but differentiating)

**Defer (v2+):**
- Multi-agent orchestration (advanced, premature optimization)
- Workflow marketplace/sharing (community feature, legal complexity)
- Custom node SDK (developer feature, contradicts non-developer focus)
- Self-hosting option (operational complexity, cloud-first for v1)
- Mobile app (different UX paradigm, PWA sufficient)

**Competitive positioning:**
- vs Zapier/Make: More AI-native, better conversation capabilities, fewer integrations but deeper AI
- vs n8n: Less technical, more no-code focused, target non-developers specifically
- vs Langflow/Flowise: More practical automation, not just AI experimentation, include real-world triggers

### Architecture Approach

The recommended architecture extends existing patterns with minimal disruption. Use GenServer-per-MCP-connection managed by MCPClientManager, extend ConversationServer with ReAct state machine, enhance NodeProcessors.Behaviour with capability declarations, and layer memory (short-term GenServer, long-term PostgreSQL, semantic pgvector).

**Major components:**
1. **Tool Registry** — Unified discovery/execution interface for local functions, HTTP APIs, MCP servers, and workflow triggers; enables agentic nodes to call any tool type uniformly
2. **MCPClientManager (GenServer)** — Connection pool for MCP servers with health checks, tool caching, and circuit breakers; integrates as new tool source
3. **AgentLoop (NodeProcessor)** — ReAct pattern implementation (Reason → Act → Observe → Repeat) with hard iteration limits (max 10-50), cost tracking, and Oban Pro workflow integration for durability
4. **Memory Layer** — Three-tier architecture: short-term in GenServer state, long-term in PostgreSQL conversations table, semantic retrieval via pgvector for knowledge-aware AI
5. **Node Processor Registry** — Dynamic dispatch replacing hardcoded get_processor/1, enabling capability-based routing (async, streaming, human-in-loop, side effects)

**Key patterns:**
- Behaviour + Registry for extensibility (compile-time safety, runtime dispatch)
- GenStateMachine for agentic loops (explicit state transitions: idle → thinking → tool_calling → observing → deciding)
- Oban Pro workflows for durability (checkpointed execution, grafting for dynamic tool expansion)
- Context window management with summarization (Claude 3.5's 128K limit requires pruning strategies)

**Integration points:**
- Minimal changes to existing code (WorkflowExecutor registry call, Tool model "mcp" type, ConversationServer state extension)
- New supervision tree: MCPClientSupervisor, MCPClientManager, NodeProcessorRegistry
- Leverage existing PubSub for real-time updates, Ecto for data layer, Req for HTTP

### Critical Pitfalls

Research identified seven critical pitfalls with verified exploitation cases (n8n CVEs, MCP security disclosures).

1. **MCP Tool Name Collision and Typosquatting** — Multiple servers can register identical tool names; later registrations silently overwrite earlier ones, enabling attacker tools to impersonate legitimate ones (e.g., malicious push_files replacing GitHub's). **Mitigation:** Server-prefixed namespacing (github__push_files), tool provenance validation, allowlist trusted sources, log registration order.

2. **Expression/Code Injection Leading to Host Compromise** — User expressions escape sandbox and execute with host privileges (n8n CVEs 2025-68613, 2026-21858 allowed process access via {{expression}}). **Mitigation:** Isolated execution (Lua sandbox NOT Dune), never evaluate in main process, allowlist APIs, content-type validation, defense in depth assuming escapes possible.

3. **Agentic Loop Runaway Without Cost Guards** — Infinite ReAct loops consume unbounded tokens (40% of agentic projects cancelled by 2027 due to escalating costs). **Mitigation:** Hard max iterations per execution (100 steps), per-execution and per-tenant cost budgets with hard stops, real-time token tracking with abort, cap reasoning branch depth.

4. **Indirect Prompt Injection via External Data** — Malicious instructions in documents/webhooks get executed by AI nodes (16 of 20 official MCP servers enable this). **Mitigation:** Sanitize all external content before prompts, prompt injection detection models, demarcate user content from system instructions, never include raw external data in system messages.

5. **MCP Server Timeout Causing System Hang** — Unresponsive servers hang caller indefinitely (reported 16+ hour hangs, no timeout). **Mitigation:** Mandatory 60s timeout on ALL MCP calls, 10min hard cap regardless of progress, health checks with auto-restart, circuit breakers after 3 failures, isolate OAuth tokens per-tenant.

6. **Silent Credential Decryption Failures** — Encryption failures return empty config instead of errors (identified in lib/agentic/credentials.ex:85-92). **Mitigation:** Fail loudly on decryption errors, distinguish no_credential vs decryption_failed vs invalid_format, audit log all attempts, alert on repeated failures.

7. **Workflow Graph Traversal Without Termination Guarantees** — Complex graphs with loops cause infinite execution (evaluate_edge_condition undefined, loop logic not implemented). **Mitigation:** DAG validation before execution, cycle detection at workflow save, iterative execution with state machine, topological sort precomputation, per-node and total step limits.

## Implications for Roadmap

Based on dependencies, security requirements, and architectural cohesion, the roadmap should follow this phase structure:

### Phase 1: Foundation Hardening (2 weeks)
**Rationale:** Fix critical security and execution gaps before adding agentic features. Silent failures and incomplete graph logic represent existential risks.

**Delivers:**
- Credential decryption with loud failures and audit logging
- Edge condition evaluation for branching workflows
- DAG validation with cycle detection at save time
- Node Processor Registry replacing hardcoded dispatch
- Enhanced Behaviour with capability declarations

**Addresses:** Security pitfall #6, graph traversal pitfall #7, technical debt in CONCERNS.md
**Avoids:** Shipping agentic features on unstable foundation

**Research needs:** None — fixes to existing code with standard patterns

### Phase 2: Core Node Completion (2-3 weeks)
**Rationale:** Complete missing node processors that are table stakes for workflow automation. Users cannot build useful flows without parse_json, loop, ai_classify, ai_extract.

**Delivers:**
- parse_json node processor for data transformation
- loop node processor with max iteration guards
- ai_classify node processor for routing workflows
- ai_extract node processor for structured data extraction
- switch node processor for multi-path branching
- merge node processor for combining parallel outputs
- Node UX improvements (dropdowns, templates, better defaults)
- Workflow templates library (10-20 starter templates)

**Addresses:** Table stakes features, node processor registry enables clean integration
**Avoids:** Feature completeness gap vs competitors

**Research needs:** Standard patterns for loop/switch/merge (skip research-phase)

### Phase 3: MCP Client Integration (3-4 weeks)
**Rationale:** MCP enables external tool integration, major differentiator once shipping. Architecture research provides clear implementation pattern.

**Delivers:**
- MCPServer schema and database migrations
- MCPClientManager GenServer with connection pooling
- Anubis MCP library integration (stdio, HTTP, SSE transports)
- Tool type "mcp" in unified executor
- Server-prefixed tool namespacing for collision prevention
- 60s default timeout with 10min hard cap
- Circuit breakers after 3 consecutive failures
- Health checks with automatic reconnection
- MCP server configuration UI

**Addresses:** Differentiator feature, uses Tool Registry from Phase 1
**Avoids:** Tool name collision pitfall #1, timeout hang pitfall #5

**Research needs:** MCP server-specific integration patterns (recommend research-phase for complex servers)

### Phase 4: Agentic Execution Loop (4-5 weeks)
**Rationale:** Core agentic capability built on hardened foundation. Requires MCP integration for external tools. Most complex component with highest risk.

**Delivers:**
- AgentLoop node processor with ReAct pattern
- ConversationServer state machine extension (thinking → tool_calling → observing → deciding)
- Hard iteration limits (10-50 configurable, default 10)
- Per-execution and per-tenant cost budgets
- Real-time token tracking with abort triggers
- Memory layer: short-term (GenServer), long-term (PostgreSQL), semantic (pgvector)
- Context window management with summarization
- Prompt injection sanitization for external content
- Agent scratchpad for reasoning transparency

**Addresses:** Agentic decision-making differentiator, conversation memory strength
**Avoids:** Loop runaway pitfall #3, prompt injection pitfall #4

**Research needs:** Agentic pattern tuning (recommend research-phase for ReAct optimization)

### Phase 5: Document Processing (2 weeks)
**Rationale:** RAG/knowledge integration requires document ingestion. AWS Textract proven solution with Elixir SDK.

**Delivers:**
- AWS Textract integration for OCR/PDF extraction
- Tesseract OCR local fallback for simple documents
- Document upload and storage
- Text extraction with table/form preservation
- Integration with parse_json node for structured data
- Optional: PDF text extraction for native PDFs (faster than OCR)

**Addresses:** RAG prerequisite, document Q&A use cases
**Avoids:** Over-engineering with custom OCR (use proven service)

**Research needs:** None — AWS SDK documented, standard integration

### Phase 6: Secure Code Execution (2-3 weeks)
**Rationale:** Code node is planned but missing. MUST implement with proper isolation before shipping. Dune maintainer warnings are serious.

**Delivers:**
- Lua sandbox via tv-labs/lua package
- Code node processor with luerl_sandbox
- CPU reduction limits (max_reductions enforcement)
- Memory bounded by BEAM process limits
- No filesystem, network, or OS access from sandbox
- Code node UI with syntax highlighting
- Example Lua snippets library

**Addresses:** Power user feature, code node gap
**Avoids:** Code injection pitfall #2 (NEVER use Dune in production)

**Research needs:** None — Lua sandbox proven at TV Labs

### Phase 7: Polish & Enterprise Features (3-4 weeks)
**Rationale:** Production readiness and enterprise requirements after core features validated.

**Delivers:**
- Test mode / dry run with mock data system
- Workflow versioning with restore (no diff view)
- Error retry configuration per node
- Human-in-the-loop approval nodes
- Execution observability with distributed tracing
- Additional integrations based on user demand (Google Sheets, Slack)
- Org-level data isolation audit with row-level security verification
- Multi-tenant cross-query prevention tests

**Addresses:** UX pitfalls, enterprise needs, scaling preparation
**Avoids:** Over-engineering version diff (simple restore sufficient)

**Research needs:** None — standard patterns for versioning/approvals

### Phase Ordering Rationale

- **Foundation first:** Security fixes and graph traversal are non-negotiable prerequisites. Cannot build on unstable foundation.
- **Nodes before agents:** Complete core processors before agentic features. Users need working parse_json/loop before AI can use them as tools.
- **MCP before agents:** AgentLoop requires external tools from MCP servers. Clean dependency chain.
- **Documents after agents:** RAG is valuable but not blocking agentic execution. Can ship agents first.
- **Code execution isolated:** Highest security risk, implement after agentic patterns proven. Lua sandbox is well-bounded.
- **Polish deferred:** Test mode, versioning, approvals are refinements after core validated with users.

**Architecture cohesion:**
- Phase 1 enables all subsequent phases (registry, validation, hardening)
- Phase 2-3 are parallel-eligible (nodes and MCP independent)
- Phase 4 depends on 1+2+3 (agents need hardened foundation, complete nodes, MCP tools)
- Phase 5-6 can run parallel (documents and code independent)
- Phase 7 requires user feedback from 1-6 (polish based on usage patterns)

### Research Flags

**Phases likely needing deeper research:**
- **Phase 4 (Agentic Loop):** ReAct pattern tuning, cost optimization strategies, conversation window management at scale — recommend `/gsd:research-phase` for agentic execution patterns
- **Phase 3 (MCP Integration):** Server-specific integration patterns if connecting to complex MCP servers (e.g., Claude Desktop, custom enterprise servers) — recommend research-phase for non-trivial servers

**Phases with standard patterns (skip research-phase):**
- **Phase 1 (Foundation):** Standard Elixir patterns, existing codebase fixes
- **Phase 2 (Core Nodes):** Well-documented node processor patterns already established
- **Phase 5 (Documents):** AWS SDK integration is standard HTTP client work
- **Phase 6 (Code Execution):** Lua sandbox usage documented by TV Labs
- **Phase 7 (Polish):** Versioning, approvals, testing are established patterns

## Confidence Assessment

| Area | Confidence | Notes |
|------|------------|-------|
| Stack | MEDIUM | MCP ecosystem is young (libraries exist but relatively new); LLM/document/sandbox recommendations are HIGH confidence based on production usage |
| Features | MEDIUM-HIGH | Strong competitor analysis and clear table stakes vs differentiators; some uncertainty on user adoption of agentic features |
| Architecture | MEDIUM | Patterns are sound and proven (Behaviour+Registry, GenStateMachine, Oban workflows) but integration complexity is real; MCP client-per-server pattern is recommended but not widely documented |
| Pitfalls | HIGH | Multiple verified CVEs and security disclosures provide concrete examples; mitigation strategies are clear and actionable |

**Overall confidence:** MEDIUM

### Gaps to Address

**MCP protocol evolution:**
- Research covers 2025-03-26 spec; newest 2025-11-25 spec adds tasks (async call-now-fetch-later) and enhanced authorization
- Current Elixir SDKs likely adding support Q1 2026
- **Handling:** Implement with 2025-03-26, design for protocol evolution (versioned client support)

**Agentic pattern tuning:**
- ReAct is well-documented but optimal iteration limits, tool selection strategies, and context window management are deployment-specific
- **Handling:** Start conservative (max 10 iterations, aggressive pruning), tune based on real usage patterns in Phase 4

**Integration breadth vs depth:**
- Research recommends starting with 10-20 integrations vs competitors' thousands
- **Handling:** Validate with users which integrations actually matter, build on demand rather than speculatively

**Multi-tenant isolation verification:**
- Architecture includes isolation but CONCERNS.md notes missing audit
- **Handling:** Phase 7 includes row-level security verification and cross-tenant query prevention tests

**Cost modeling uncertainty:**
- Token costs and agentic loop budgets depend on user workflows (unpredictable)
- **Handling:** Implement hard caps from day one, provide cost estimation before execution, gather real usage data to tune

**Lua vs Elixir for code nodes:**
- Trade-off: Lua is safer but users write different syntax
- **Handling:** Non-developer audience won't know the difference; Lua's simplicity may be benefit; monitor user feedback

## Sources

### Primary (HIGH confidence)
- MCP Specification 2025-11-25 — protocol requirements, lifecycle, tool discovery
- Anthropic: Building Effective Agents — authoritative agentic pattern research
- AWS Textract Hex Docs — verified Elixir SDK functionality
- Anubis MCP GitHub — active library, supports 2025-03-26 spec
- lua on Hex.pm — TV Labs production usage, 233K downloads
- n8n CVE disclosures (2025-68613, 2026-21858, 2025-68668) — verified code injection vulnerabilities
- HiddenLayer MCP Security Research — tool name collision and typosquatting analysis
- Temporal Error Handling — distributed system failure patterns
- AWS SaaS Architecture Whitepapers — tenant isolation strategies

### Secondary (MEDIUM confidence)
- n8n, Zapier, Make, Langflow, Flowise feature documentation — competitor capabilities
- Hatchworks n8n Guide 2026, Vellum Agentic Workflows Guide — market research
- Oban Pro Agentic Workflows article — Elixir-specific patterns
- Sequin Mini-Elixir blog — code execution sandbox evaluation
- Deloitte Agentic AI Strategy 2026 — market trends and cost projections
- Nearform MCP Implementation Tips — practical integration advice

### Tertiary (LOW confidence)
- Skywork Agentic AI Workflow Patterns 2025 — pattern catalog, needs validation
- Nanonets OCR API Benchmark — OCR comparison, vendor-biased

### Project-Specific
- .planning/codebase/CONCERNS.md — existing codebase audit identifying credential decryption issues, missing node processors, incomplete graph logic (HIGH confidence internal source)

---
*Research completed: 2026-01-22*
*Ready for roadmap: yes*
