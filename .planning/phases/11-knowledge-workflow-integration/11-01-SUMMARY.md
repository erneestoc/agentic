---
phase: 11-knowledge-workflow-integration
plan: 01
subsystem: database
tags: [postgresql, tsvector, gin-index, rrf, hybrid-search, pgvector, full-text-search]

# Dependency graph
requires:
  - phase: 10-knowledge-foundation
    provides: knowledge_chunks table with embedding column and HNSW index
provides:
  - tsvector generated column on knowledge_chunks for full-text search
  - GIN index on search_vector for fast keyword search
  - agent_knowledge_sources join table for agent-knowledge association
  - knowledge_hybrid_search SQL function with RRF scoring
affects: [11-02 (search engine module), 11-03 (tool registry integration), 11-04 (UI for agent-knowledge linking)]

# Tech tracking
tech-stack:
  added: []
  patterns:
    - "PostgreSQL GENERATED ALWAYS AS for derived tsvector column"
    - "RRF (Reciprocal Rank Fusion) in SQL function for hybrid search"
    - "FULL OUTER JOIN for combining semantic and keyword search results"

key-files:
  created:
    - priv/repo/migrations/20260126082643_add_knowledge_search.exs
  modified:
    - lib/agentic/knowledge/knowledge_chunk.ex

key-decisions:
  - "search_vector is a PostgreSQL GENERATED ALWAYS column, not an Ecto schema field"
  - "RRF k=50 with equal weighting for semantic and keyword search"
  - "Single SQL function for hybrid search (single roundtrip, no Elixir-side fusion)"

patterns-established:
  - "SQL function for complex search: encapsulate multi-CTE queries in PostgreSQL functions callable from Ecto"
  - "Generated columns for derived data: let PostgreSQL maintain tsvector automatically"

# Metrics
duration: 2min
completed: 2026-01-26
---

# Phase 11 Plan 01: Hybrid Search Database Infrastructure Summary

**PostgreSQL tsvector generated column, GIN index, agent-knowledge join table, and RRF hybrid search SQL function for knowledge_chunks**

## Performance

- **Duration:** 2 min
- **Started:** 2026-01-26T08:26:31Z
- **Completed:** 2026-01-26T08:28:39Z
- **Tasks:** 2
- **Files modified:** 2

## Accomplishments
- tsvector GENERATED ALWAYS column on knowledge_chunks auto-computes full-text search vector from content
- GIN index on search_vector enables fast keyword search queries
- agent_knowledge_sources join table links agents to knowledge sources with unique constraint
- knowledge_hybrid_search SQL function combines semantic (pgvector cosine) and keyword (tsvector) search using RRF scoring in a single database roundtrip

## Task Commits

Each task was committed atomically:

1. **Task 1: Create migration for hybrid search infrastructure** - `4834334` (feat)
2. **Task 2: Update KnowledgeChunk schema with search_vector field** - `9e31351` (docs)

## Files Created/Modified
- `priv/repo/migrations/20260126082643_add_knowledge_search.exs` - Migration adding tsvector column, GIN index, join table, and SQL function
- `lib/agentic/knowledge/knowledge_chunk.ex` - Added moduledoc documenting the search_vector generated column

## Decisions Made
- search_vector is a PostgreSQL GENERATED ALWAYS column, not tracked in Ecto schema -- Ecto never reads or writes it, the SQL function and GIN index handle all interactions
- RRF with k=50 and equal weighting (1.0 semantic + 1.0 keyword) per research recommendations
- Single SQL function approach for hybrid search to minimize database roundtrips
- Join table agent_knowledge_sources uses binary_id primary key and cascade deletes, consistent with existing schema patterns

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- Database infrastructure ready for Plan 11-02 (Search engine Elixir module wrapping the SQL function)
- agent_knowledge_sources table ready for Plan 11-03/11-04 (tool registry and UI integration)
- Pre-existing warning in document_processor.ex (unreachable error clause) is not related to this plan

---
*Phase: 11-knowledge-workflow-integration*
*Completed: 2026-01-26*
