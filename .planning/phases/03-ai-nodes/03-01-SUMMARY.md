---
phase: 03-ai-nodes
plan: 01
subsystem: ai
tags: [json-schema, llm, retry, elixir]

# Dependency graph
requires:
  - phase: 02-core-control-nodes
    provides: Node processors pattern with execute/2 callback
provides:
  - ex_json_schema dependency for JSON Schema validation
  - LLMUtils module with retry logic, JSON cleaning, confidence clamping
affects: [03-02-ai-classify, 03-03-ai-extract]

# Tech tracking
tech-stack:
  added: [ex_json_schema ~> 0.11]
  patterns: [exponential-backoff-with-jitter, json-response-cleaning]

key-files:
  created:
    - lib/agentic/executions/llm_utils.ex
  modified:
    - mix.exs

key-decisions:
  - "Use :rand.uniform for jitter (BEAM seeded)"
  - "Parse errors retry once only (not exponential)"
  - "Retry 429 and 5xx errors with exponential backoff"

patterns-established:
  - "LLM retry: call_with_retry/2 wraps any LLM call function"
  - "JSON cleaning: clean_json_response/1 strips markdown fences before parsing"

# Metrics
duration: 1min
completed: 2026-01-23
---

# Phase 3 Plan 1: LLM Utilities Foundation Summary

**ex_json_schema dependency and LLMUtils module with retry logic, JSON cleaning, and confidence normalization for AI node processors**

## Performance

- **Duration:** 1 min 19 sec
- **Started:** 2026-01-23T15:20:24Z
- **Completed:** 2026-01-23T15:21:43Z
- **Tasks:** 2
- **Files modified:** 2

## Accomplishments
- Added ex_json_schema ~> 0.11 for JSON Schema validation in AI nodes
- Created LLMUtils module with call_with_retry/2 exponential backoff
- Implemented clean_json_response/1 to strip markdown code fences
- Added clamp_confidence/1 and parse_json_response/1 utilities

## Task Commits

Each task was committed atomically:

1. **Task 1: Add ex_json_schema dependency** - `c65785a` (chore)
2. **Task 2: Create LLM utilities module** - `ca7fd96` (feat)

## Files Created/Modified
- `mix.exs` - Added ex_json_schema ~> 0.11 dependency
- `lib/agentic/executions/llm_utils.ex` - Shared utilities for AI node processors

## Decisions Made
- Use :rand.uniform/1 for jitter (already seeded by BEAM, no additional seeding needed)
- Parse errors retry once with same delay (not exponential) since they may be transient LLM output issues
- Rate limit (429) and server errors (5xx) use exponential backoff with jitter to avoid thundering herd

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None - straightforward implementation following the plan specification.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- LLMUtils module ready for use by AI Classify (03-02) and AI Extract (03-03) processors
- ex_json_schema available for schema validation in AI node responses
- All existing tests pass (pre-existing 5 failures in web controller tests unchanged)

---
*Phase: 03-ai-nodes*
*Completed: 2026-01-23*
