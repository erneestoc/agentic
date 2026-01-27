---
phase: 13-commerce-agents
plan: 02
subsystem: ai
tags: [ai-extract, llm, credential, bant, lead-qualification, node-types, templates]

# Dependency graph
requires:
  - phase: 10-knowledge-foundation
    provides: "LLM credential system and node type patterns"
provides:
  - "credential_id and model fields in ai_extract config_schema"
  - "BANT lead qualification template for ai_extract"
affects: [13-commerce-agents, commerce-workflows]

# Tech tracking
tech-stack:
  added: []
  patterns:
    - "credential type field for LLM provider selection in node config_schema"
    - "BANT template pattern for sales-oriented AI extraction"

key-files:
  created: []
  modified:
    - "lib/agentic/workflows/node_types.ex"
    - "lib/agentic/workflows/node_config_templates.ex"

key-decisions:
  - "Use type :credential (not :select with dynamic) for ai_extract credential_id, matching extract_text pattern"
  - "BANT qualified field is boolean with 3-of-4 threshold logic in instructions"

patterns-established:
  - "AI node credential configuration: credential_id (type :credential) + model (type :string) pattern"

# Metrics
duration: 2min
completed: 2026-01-27
---

# Phase 13 Plan 02: AI Extract Credential Config & BANT Template Summary

**LLM credential/model config fields for ai_extract node type plus BANT lead qualification template with 5 extraction fields**

## Performance

- **Duration:** 2 min
- **Started:** 2026-01-27T07:08:13Z
- **Completed:** 2026-01-27T07:10:33Z
- **Tasks:** 2
- **Files modified:** 2

## Accomplishments
- AI Extract node type now exposes credential_id and model in config UI for provider selection
- BANT lead qualification template enables one-click setup for Budget/Authority/Need/Timeline extraction
- Processor already consumed these config fields -- this change surfaces them in the workflow editor

## Task Commits

Each task was committed atomically:

1. **Task 1: Add credential_id and model to ai_extract config_schema** - `e685492` (feat)
2. **Task 2: Add BANT Lead Qualification template** - `4a17118` (feat)

## Files Created/Modified
- `lib/agentic/workflows/node_types.ex` - Added credential_id (type :credential) and model (type :string) to ai_extract config_schema
- `lib/agentic/workflows/node_config_templates.ex` - Added bant_qualification template with 5 fields (budget, authority, need, timeline, qualified)

## Decisions Made
- Used `type: :credential` for credential_id (matching extract_text node pattern) rather than `type: :select` with `dynamic: :llm_credentials` (agent node pattern) -- simpler and consistent with other AI extraction nodes
- BANT qualified field uses boolean type with instruction-level threshold (3 of 4 criteria) rather than computed scoring

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- ai_extract node now has credential configuration for non-localhost deployments
- BANT template ready for commerce agent workflows (COMM-06, COMM-07)
- Existing templates (contact_info, order_details, address) unchanged

---
*Phase: 13-commerce-agents*
*Completed: 2026-01-27*
