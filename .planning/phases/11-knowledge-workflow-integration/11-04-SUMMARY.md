---
phase: 11-knowledge-workflow-integration
plan: 04
subsystem: agents
tags: [knowledge, rag, tool-execution, agent-loop, hybrid-search]

# Dependency graph
requires:
  - phase: 11-02
    provides: "Knowledge.Search.hybrid_search for semantic+keyword search"
  - phase: 11-03
    provides: "Agent-knowledge source attachment and list_agent_knowledge_source_ids"
provides:
  - "knowledge tool type in Tool schema and ToolRegistry"
  - "Knowledge tool executor calling hybrid_search"
  - "AI Assistant auto-injection of search_knowledge tool"
  - "AgentLoop-based execution for knowledge-enabled agents"
affects: [11-knowledge-workflow-integration, 12-knowledge-ui]

# Tech tracking
tech-stack:
  added: []
  patterns:
    - "Dynamic tool injection: AI Assistant injects tools at runtime based on agent configuration"
    - "Path switching: simple LLM.chat vs AgentLoop based on knowledge source presence"
    - "Execution logging: knowledge search queries captured in node output"

key-files:
  created: []
  modified:
    - "lib/agentic/agents/tool.ex"
    - "lib/agentic/agents/tool_registry.ex"
    - "lib/agentic/executions/node_processors/ai_assistant.ex"

key-decisions:
  - "Dynamic tool injection over stored tool records for knowledge search"
  - "AgentLoop with max_iterations=5 for knowledge-enabled agents (vs simple LLM.chat)"
  - "Embedding credential falls back to agent LLM credential (works for OpenAI)"

patterns-established:
  - "Dynamic tool injection: runtime tool definitions injected based on agent associations"
  - "Path switching: AI Assistant uses simple LLM.chat or AgentLoop depending on tool needs"

# Metrics
duration: 2min
completed: 2026-01-26
---

# Phase 11 Plan 04: Knowledge Tool Pipeline Summary

**Knowledge search wired into agent tool execution: "knowledge" tool type, ToolRegistry executor via hybrid_search, AI Assistant auto-injects search_knowledge when knowledge sources attached**

## Performance

- **Duration:** 2 min
- **Started:** 2026-01-26T08:40:05Z
- **Completed:** 2026-01-26T08:42:19Z
- **Tasks:** 2
- **Files modified:** 3

## Accomplishments
- Added "knowledge" as a valid tool type across Tool schema and ToolRegistry
- Implemented execute_knowledge_tool/3 that dispatches to Knowledge.Search.hybrid_search and formats results for LLM consumption
- AI Assistant node processor automatically detects attached knowledge sources and injects search_knowledge tool
- Knowledge-enabled agents use AgentLoop (ReAct pattern) for iterative tool execution; non-knowledge agents unchanged

## Task Commits

Each task was committed atomically:

1. **Task 1: Add knowledge tool type and ToolRegistry executor** - `7cec46e` (feat)
2. **Task 2: Wire knowledge tools into AI Assistant node processor** - `5533af6` (feat)

## Files Created/Modified
- `lib/agentic/agents/tool.ex` - Added "knowledge" to @tool_types for schema validation
- `lib/agentic/agents/tool_registry.ex` - Added knowledge type validation, dispatch case, execute_knowledge_tool/3, and format_knowledge_results/1
- `lib/agentic/executions/node_processors/ai_assistant.ex` - Rewrote execute_with_assistant to detect knowledge sources, inject search_knowledge tool, use AgentLoop, and extract knowledge search activity

## Decisions Made
- **Dynamic tool injection over stored tool records:** The search_knowledge tool is built at runtime from agent's knowledge source associations, not stored in agent_tools table. This means adding/removing knowledge sources immediately takes effect.
- **AgentLoop with max_iterations=5:** Knowledge-enabled agents use the ReAct loop (allowing multiple search iterations) instead of simple LLM.chat. Cap of 5 iterations is lower than default 10 since knowledge search typically needs 1-2.
- **Embedding credential fallback:** Uses agent.settings["embedding_credential_id"] if set, falls back to agent.credential_id (works for OpenAI which uses same API key for embeddings and chat).

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- Knowledge search is fully wired into the agent execution pipeline
- Ready for plan 11-05 (end-to-end integration testing or UI wiring)
- Pre-existing 5 test failures in web controller tests remain (carried forward from v1.0)

---
*Phase: 11-knowledge-workflow-integration*
*Completed: 2026-01-26*
