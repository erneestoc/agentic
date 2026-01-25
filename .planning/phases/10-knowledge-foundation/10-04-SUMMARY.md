---
phase: 10-knowledge-foundation
plan: 04
subsystem: knowledge
tags: [oban, document-processing, text-extraction, embeddings, pipeline]

# Dependency graph
requires:
  - phase: 10-01
    provides: Knowledge context with CRUD operations, KnowledgeSource schema
  - phase: 10-02
    provides: Sanitizer for prompt injection prevention
  - phase: 10-03
    provides: Chunker for text splitting
provides:
  - Document text extraction via extractous_ex
  - Async document processing Oban worker
  - Full pipeline: extract -> sanitize -> chunk -> embed
  - Real-time status updates via PubSub
affects: [10-05, 11-knowledge-api, 12-agent-rag]

# Tech tracking
tech-stack:
  added:
    - extractous_ex ~> 0.1.0 (Rust-based Tika wrapper for PDF/text extraction)
  patterns:
    - "Oban worker with status broadcasting via PubSub"
    - "Pipeline orchestration with with/else error handling"
    - "Batch embedding processing (100 at a time)"

key-files:
  created:
    - lib/agentic/knowledge/extractor.ex
    - lib/agentic/workers/document_processor.ex
  modified:
    - mix.exs
    - config/config.exs

key-decisions:
  - "Use extractous_ex (Rust-based Tika) for document extraction instead of pure Elixir"
  - "Max text extraction length 500,000 chars to prevent memory issues"
  - "Embedding batch size of 100 (OpenAI API limit)"
  - "Capture errors on KnowledgeSource instead of raising for user visibility"

patterns-established:
  - "PubSub topic pattern: knowledge:{source_id} for status updates"
  - "Sanitization log stored on KnowledgeSource for audit trail"

# Metrics
duration: 2min
completed: 2026-01-25
---

# Phase 10 Plan 04: Document Processing Pipeline Summary

**One-liner:** Async document processor with extractous_ex extraction, Oban worker on knowledge queue, status broadcasting via PubSub

## Performance

- **Duration:** 2 min
- **Started:** 2026-01-25T14:27:38Z
- **Completed:** 2026-01-25T14:30:01Z
- **Tasks:** 3
- **Files created:** 2
- **Files modified:** 2

## Accomplishments

- Added extractous_ex dependency for PDF, text, and markdown extraction
- Configured Oban knowledge queue with concurrency 3
- Created Extractor module wrapping extractous_ex with 500K char limit
- Built DocumentProcessor Oban worker with full processing pipeline
- Implemented real-time status broadcasting via PubSub
- Added severe malicious content detection before processing
- Store sanitization log on KnowledgeSource for audit

## Task Commits

Each task was committed atomically:

1. **Task 1: Add extractous_ex dependency and configure Oban queue** - `d812b1c` (feat)
2. **Task 2: Create Extractor module for document text extraction** - `2a58c22` (feat)
3. **Task 3: Create DocumentProcessor Oban worker** - `46acbd6` (feat)

## Files Created

- `lib/agentic/knowledge/extractor.ex` - Wraps extractous_ex for document text extraction
- `lib/agentic/workers/document_processor.ex` - Oban worker orchestrating full pipeline

## Files Modified

- `mix.exs` - Added extractous_ex ~> 0.1.0 dependency
- `config/config.exs` - Added knowledge queue to Oban configuration

## Processing Pipeline

The DocumentProcessor executes this pipeline:

```
1. extracting_text -> Extract text from file via Extractor
2. (check)         -> Reject if severely malicious
3. chunking        -> Sanitize text (remove injection patterns)
4. chunking        -> Split into embedding-sized chunks
5. embedding       -> Generate embeddings in batches of 100
6. ready           -> Store chunks with embeddings, cleanup temp file
```

On failure, the source is marked "failed" with error_message for user visibility.

## Decisions Made

1. **extractous_ex over pure Elixir** - Rust-based Tika wrapper provides robust extraction for PDFs, DOC, etc.
2. **500K character limit** - Prevents memory issues on very large documents
3. **Errors captured, not raised** - Failed documents store error on KnowledgeSource for user visibility
4. **Batch size 100** - OpenAI API limit for embedding requests

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None - all tasks completed smoothly.

## User Setup Required

None - extractous_ex uses precompiled NIF, no external service configuration required.

## Next Phase Readiness

- DocumentProcessor ready for integration with file upload LiveView (10-05)
- PubSub topic `knowledge:{id}` established for real-time status updates
- Pipeline tested with text files, ready for PDF and markdown
- Note: Actual end-to-end testing requires OpenAI credential and database setup

---
*Phase: 10-knowledge-foundation*
*Completed: 2026-01-25*
