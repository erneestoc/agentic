---
phase: 11-knowledge-workflow-integration
plan: 02
subsystem: search
tags: [hybrid-search, pgvector, tsvector, rrf, mox, tdd, embeddings]

# Dependency graph
requires:
  - phase: 11-knowledge-workflow-integration
    plan: 01
    provides: knowledge_hybrid_search SQL function, tsvector column, GIN index
provides:
  - Agentic.Knowledge.Search module with hybrid_search/2 function
  - Mox mock for Agentic.Embeddings.Provider behaviour
affects: [11-03 (tool registry integration), 11-04 (agent-knowledge UI), 11-05 (conversation-aware search)]

# Tech tracking
tech-stack:
  added: []
  patterns:
    - "Raw SQL via Repo.query for PostgreSQL function calls with type casting"
    - "Mox-based embeddings mock using embeddings_module option for DI"
    - "UUID binary/string conversion for Postgrex raw queries"

key-files:
  created:
    - lib/agentic/knowledge/search.ex
    - test/agentic/knowledge/search_test.exs
  modified:
    - test/support/mocks.ex

key-decisions:
  - "Repo.query with raw SQL for calling knowledge_hybrid_search (Ecto fragments don't work well with table-returning SQL functions)"
  - "embeddings_module option for dependency injection (defaults to OpenAI, swappable to MockProvider in tests)"
  - "Explicit ORDER BY rrf_score DESC in outer query (JOIN can break function's internal ordering)"
  - "UUID binary/string conversion: dump to binary for Postgrex params, cast back to string in results"
  - "Decimal rrf_score converted to float for easier downstream consumption"

patterns-established:
  - "SQL function calling pattern: Repo.query with explicit type casts ($1::text, $2::vector, etc.)"
  - "Embeddings mock pattern: Mox mock for Provider behaviour via embeddings_module option"

# Metrics
duration: 5min
completed: 2026-01-26
---

# Phase 11 Plan 02: Hybrid Knowledge Search Summary

**TDD-built hybrid search engine wrapping knowledge_hybrid_search SQL function with Mox-mocked embedding calls, RRF-ranked results, and source attribution**

## Performance

- **Duration:** 5 min
- **Started:** 2026-01-26T08:31:58Z
- **Completed:** 2026-01-26T08:36:39Z
- **Tasks:** 3 (RED, GREEN, REFACTOR)
- **Files modified:** 3

## Accomplishments
- Knowledge.Search.hybrid_search/2 combines semantic and keyword search via the knowledge_hybrid_search SQL function
- 8 test cases covering ranked results, empty sources, no matches, limit, source attribution, filtering, error handling, and result structure
- Mox mock for Embeddings.Provider behaviour enables testing without external API calls
- Results include source_name from knowledge_sources join for attribution

## Task Commits

Each task was committed atomically:

1. **RED: Add failing tests for hybrid search** - `a2e4999` (test)
2. **GREEN: Implement hybrid search engine** - `9f48552` (feat)
3. **REFACTOR: Clean up test helper** - `11d871a` (refactor)

## Files Created/Modified
- `lib/agentic/knowledge/search.ex` - Hybrid search engine module (112 lines) with hybrid_search/2 calling knowledge_hybrid_search SQL function
- `test/agentic/knowledge/search_test.exs` - 8 test cases (226 lines) covering all search behaviors with Mox-mocked embeddings
- `test/support/mocks.ex` - Added Embeddings.MockProvider Mox mock

## Decisions Made
- Used Repo.query with raw SQL rather than Ecto fragments for calling knowledge_hybrid_search -- Ecto fragments don't support table-returning SQL functions well
- Added explicit ORDER BY in the outer query after JOIN with knowledge_sources -- JOINs can break ordering from the SQL function
- Used embeddings_module option for dependency injection rather than Application config -- simpler, no global state, test-specific
- Converted Decimal rrf_score to float in results -- easier for downstream consumers to compare and use
- UUID binary/string conversion handled in the Search module -- Postgrex raw queries require binary UUIDs while Ecto uses string UUIDs

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Added explicit ORDER BY to outer query**
- **Found during:** GREEN phase (Task 2)
- **Issue:** JOIN with knowledge_sources broke the ordering from the SQL function's internal ORDER BY
- **Fix:** Added `ORDER BY hs.rrf_score DESC` to the outer SELECT query
- **Files modified:** lib/agentic/knowledge/search.ex
- **Verification:** Test for descending rrf_score ordering passes
- **Committed in:** `9f48552` (GREEN phase commit)

**2. [Rule 3 - Blocking] UUID binary/string conversion for Postgrex**
- **Found during:** GREEN phase (Task 2)
- **Issue:** Postgrex raw queries expect binary UUIDs (16 bytes) but Ecto schemas return string UUIDs, causing DBConnection.EncodeError
- **Fix:** Added uuid_to_binary!/1 for params and cast_column/2 for results to convert between formats
- **Files modified:** lib/agentic/knowledge/search.ex
- **Verification:** All tests pass with proper UUID handling
- **Committed in:** `9f48552` (GREEN phase commit)

---

**Total deviations:** 2 auto-fixed (1 bug, 1 blocking)
**Impact on plan:** Both fixes necessary for correct operation. No scope creep.

## Issues Encountered

None beyond the auto-fixed deviations above.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- hybrid_search/2 is ready for integration into the tool registry (Plan 11-03)
- Embeddings mock pattern established for future tests needing embedding calls
- The embeddings_module option provides clean DI for the tool registry to pass through

---
*Phase: 11-knowledge-workflow-integration*
*Completed: 2026-01-26*
