# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-01-25)

**Core value:** Non-developers can build flexible, intelligent automation workflows through a visual interface that "just works"
**Current focus:** Phase 11 complete (Knowledge Workflow Integration)

## Current Position

Phase: 11 of 17 (Knowledge Workflow Integration)
Plan: 5 of 5 in current phase
Status: Phase complete
Last activity: 2026-01-26 — Completed 11-05-PLAN.md (Agent Knowledge Source UI)

Progress: [████████░░] ~31%

## Performance Metrics

**Velocity:**
- Total plans completed: 11 (v2.0) (10-01, 10-02, 10-03, 10-04, 10-05, 10-06, 11-01, 11-02, 11-03, 11-04, 11-05)
- Average duration: 5 min
- Total execution time: 0.8 hours

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| 10-knowledge-foundation | 6 | 37 min | 6 min |
| 11-knowledge-workflow-integration | 5 | 15 min | 3 min |

**Recent Trend:**
- Last 5 plans: 5 min (11-02), 3 min (11-03), 2 min (11-04), 3 min (11-05)
- Trend: stable

*Updated after each plan completion*

## Accumulated Context

### Decisions

Decisions are logged in PROJECT.md Key Decisions table.
Recent decisions affecting current work:

- [v1.0]: pgvector with HNSW index for semantic search (foundation for knowledge system)
- [v2.0]: Zero-config knowledge ingestion (opinionated defaults, no DIY vector DB)
- [10-02]: Compile-time regex compilation for sanitizer patterns (performance optimization)
- [10-02]: Two-tier detection: sanitize/1 for cleanup, severely_malicious?/1 for rejection
- [10-03]: 4 chars/token heuristic for token estimation (no tokenizer dependency)
- [10-03]: Separator hierarchy: paragraph > line > sentence > word > char
- [10-01]: Status-based processing pipeline: uploading -> extracting_text -> chunking -> embedding -> ready
- [10-01]: Cascade delete from knowledge_sources to chunks for cleanup simplicity
- [10-04]: Use extractous_ex (Rust Tika wrapper) for robust document extraction
- [10-04]: 500K char max extraction limit to prevent memory issues
- [10-04]: Capture processing errors on KnowledgeSource for user visibility
- [10-05]: Auto-upload with progress callback for immediate processing feedback
- [10-05]: PubSub per-source subscription for granular real-time updates
- [10-06]: Keep single-arity unscoped getters with @doc false for worker/internal use
- [10-06]: Org-scoped getters pattern: web-facing code passes %Organization{} to context functions
- [11-01]: search_vector is PostgreSQL GENERATED ALWAYS column, not tracked in Ecto schema
- [11-01]: RRF hybrid search in single SQL function (k=50, equal weighting)
- [11-02]: Repo.query with raw SQL for calling table-returning SQL functions (not Ecto fragments)
- [11-02]: embeddings_module option for DI in Search module (testable without API calls)
- [11-03]: Knowledge source attachment via join table functions, not Agent changeset
- [11-03]: list_agent_knowledge_sources/1 filters to status=ready only
- [11-04]: Dynamic tool injection over stored tool records for knowledge search
- [11-04]: AgentLoop with max_iterations=5 for knowledge-enabled agents (vs simple LLM.chat)
- [11-04]: Embedding credential falls back to agent LLM credential (works for OpenAI)
- [11-05]: Dropdown-based attach with form submit, button-based detach with confirmation dialog
- [11-05]: Reload agent and available sources after each mutation for UI consistency

### Pending Todos

None yet.

### Blockers/Concerns

Pre-existing test failures (5) in web controller tests — carried forward from v1.0.

## Session Continuity

Last session: 2026-01-26T08:49:08Z
Stopped at: Completed 11-05-PLAN.md (Agent Knowledge Source UI) — Phase 11 complete
Resume file: None

---
*v2.0 milestone started: 2026-01-25*
*Previous milestone: v1.0 shipped 2026-01-25 (Phases 1-9)*
