---
phase: 14-nl-builder-core
plan: 01
subsystem: ai
tags: [nl-builder, llm-tools, ecto, workflows]

# Dependency graph
requires:
  - phase: 13.3-testability-architecture
    provides: Test infrastructure and coverage patterns
provides:
  - NLBuilderSession schema with conversation/workflow links
  - NLBuilder context for session CRUD
  - Discovery tools for AI agent (node types, credentials)
affects: [14-02, 14-03, 14-04, 14-05]

# Tech tracking
tech-stack:
  added: []
  patterns: [context-with-conversation-creation, discovery-tools-for-llm]

key-files:
  created:
    - lib/agentic/nl_builder/session.ex
    - lib/agentic/nl_builder.ex
    - lib/agentic/nl_builder/tools.ex
    - priv/repo/migrations/20260129012341_create_nl_builder_sessions.exs
    - test/agentic/nl_builder/tools_test.exs
  modified:
    - lib/agentic/conversations/conversation.ex

key-decisions:
  - "Session schema links organization, conversation, workflow, and user"
  - "Context field stores arbitrary JSON for plan, clarifications, preferences"
  - "Discovery tools expose provider field as 'type' for LLM consistency"
  - "Added nl_builder to valid conversation channels"

patterns-established:
  - "NLBuilder session creation auto-creates conversation with nl_builder channel"
  - "Tools.execute/3 dispatcher pattern for LLM tool invocation"
  - "Credential metadata exposed without secrets via format_credentials/1"

# Metrics
duration: 4min
completed: 2026-01-28
---

# Phase 14 Plan 01: NL Builder Foundation Summary

**NLBuilderSession schema with conversation/workflow associations, context module for session management, and discovery tools for AI agent to explore node types and credentials**

## Performance

- **Duration:** 4 min
- **Started:** 2026-01-28T18:23:00Z
- **Completed:** 2026-01-28T18:27:00Z
- **Tasks:** 3
- **Files modified:** 6

## Accomplishments
- NLBuilderSession schema with belongs_to associations for org, conversation, workflow, and user
- NLBuilder context providing create_session, get_session!, update_session, link_workflow, and more
- Discovery tools module with list_node_types, get_node_type_details, list_credentials
- Comprehensive test suite with 17 passing tests

## Task Commits

Each task was committed atomically:

1. **Task 1: Create NLBuilderSession schema and migration** - `d78fa52` (feat)
2. **Task 2: Create NLBuilder context module** - `5da4301` (feat)
3. **Task 3: Create discovery tools for AI agent** - `b6553a7` (feat)

## Files Created/Modified
- `lib/agentic/nl_builder/session.ex` - NLBuilderSession Ecto schema with conversation/workflow associations
- `lib/agentic/nl_builder.ex` - Context module for session CRUD and conversation integration
- `lib/agentic/nl_builder/tools.ex` - Discovery tools for AI agent (node types, credentials)
- `priv/repo/migrations/20260129012341_create_nl_builder_sessions.exs` - Migration for nl_builder_sessions table
- `test/agentic/nl_builder/tools_test.exs` - Comprehensive test suite for discovery tools
- `lib/agentic/conversations/conversation.ex` - Added nl_builder to valid channels

## Decisions Made
- Session context field stores arbitrary JSON (plan, clarifications, preferences) rather than structured fields
- Discovery tools use execute/3 dispatcher pattern matching tool name to internal functions
- Credential provider field exposed as "type" in tool output for LLM semantic consistency
- Session creation automatically creates linked conversation with nl_builder channel
- Fixed category validation in list_node_types to check category exists in NodeTypes.categories() rather than relying on String.to_existing_atom rescue

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Fixed category validation in list_node_types**
- **Found during:** Task 3 (Discovery tools)
- **Issue:** String.to_existing_atom("invalid") doesn't raise when atom doesn't exist; subsequent NodeTypes.categories()[nil] returns nil causing BadMapError
- **Fix:** Changed to try/rescue for atom conversion plus explicit nil check on categories map lookup
- **Files modified:** lib/agentic/nl_builder/tools.ex
- **Verification:** Test "returns error for invalid category" passes
- **Committed in:** b6553a7 (Task 3 commit)

**2. [Rule 1 - Bug] Fixed credential field name mismatch**
- **Found during:** Task 3 (Discovery tools)
- **Issue:** Plan used cred.type but Credential schema uses provider field
- **Fix:** Changed all references from cred.type to cred.provider
- **Files modified:** lib/agentic/nl_builder/tools.ex
- **Verification:** Tests pass with correct credential type filtering
- **Committed in:** b6553a7 (Task 3 commit)

---

**Total deviations:** 2 auto-fixed (2 bugs)
**Impact on plan:** Both auto-fixes necessary for correctness. No scope creep.

## Issues Encountered
None - straightforward implementation following existing patterns.

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- Session infrastructure complete for workflow building conversations
- Discovery tools ready for AI agent integration
- Ready for Plan 02: Workflow manipulation tools

---
*Phase: 14-nl-builder-core*
*Completed: 2026-01-28*
