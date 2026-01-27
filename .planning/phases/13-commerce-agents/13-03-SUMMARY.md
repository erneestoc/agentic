---
phase: 13-commerce-agents
plan: 03
subsystem: agents
tags: [stripe, ai-assistant, dynamic-tools, commerce, payment-link, order-status]

# Dependency graph
requires:
  - phase: 11-knowledge-workflow-integration
    provides: "Dynamic tool injection pattern in AIAssistant, AgentLoop with ReAct"
  - phase: 12-stripe-integration
    provides: "Stripe adapter, tool registry with action-based dispatch"
  - phase: 13-commerce-agents plan 01
    provides: "check_order_status action in tool registry and Stripe adapter"
provides:
  - "AIAssistant unified dynamic tool collection (knowledge + stripe + future)"
  - "Stripe tool injection (create_payment_link, check_order_status) based on agent settings"
  - "Commerce Settings UI card on agent detail page with credential dropdown and mode selector"
affects: [13-commerce-agents plan 04, future agent tool extensions]

# Tech tracking
tech-stack:
  added: []
  patterns:
    - "Unified collect-all-dynamic-tools pattern in AIAssistant (replaces dual-path if/else)"
    - "Agent settings as central config point for Stripe credential and mode"
    - "Commerce Settings card pattern on agent detail page"

key-files:
  created: []
  modified:
    - "lib/agentic/executions/node_processors/ai_assistant.ex"
    - "lib/agentic_web/live/agent_live/show.ex"

key-decisions:
  - "Unified tool collection pattern: collect knowledge + stripe tools into single list, one decision point for AgentLoop vs LLM.chat"
  - "Agent settings store stripe_credential_id and stripe_mode (matching embedding_credential_id pattern)"
  - "Two separate tool names (create_payment_link, check_order_status) for better LLM tool selection"

patterns-established:
  - "Collect-all-dynamic-tools: build list of dynamic tools from multiple sources, single if/else on empty vs non-empty"
  - "Commerce Settings UI card: credential dropdown + mode selector on agent detail page"

# Metrics
duration: 2min
completed: 2026-01-27
---

# Phase 13 Plan 03: AI Assistant Stripe Tool Injection & Commerce UI Summary

**Unified dynamic tool collection in AIAssistant with Stripe create_payment_link and check_order_status injection, plus Commerce Settings UI on agent detail page**

## Performance

- **Duration:** 2 min
- **Started:** 2026-01-27T07:13:29Z
- **Completed:** 2026-01-27T07:15:29Z
- **Tasks:** 2
- **Files modified:** 2

## Accomplishments
- AIAssistant refactored from dual-path if/else to unified collect-all-dynamic-tools pattern
- Stripe tools (create_payment_link, check_order_status) injected when agent has stripe_credential_id in settings
- Agent detail page has Commerce Settings card with Stripe credential dropdown and mode selector
- Knowledge and Stripe tools can coexist on the same agent

## Task Commits

Each task was committed atomically:

1. **Task 1: Refactor AIAssistant with unified dynamic tool collection and Stripe injection** - `e2617b6` (feat)
2. **Task 2: Add Stripe credential configuration to Agent detail page** - `ae47150` (feat)

## Files Created/Modified
- `lib/agentic/executions/node_processors/ai_assistant.ex` - Refactored execute_with_assistant to collect-all-dynamic-tools pattern; added build_knowledge_tool/2, build_stripe_tools/2, get_stripe_credential_id/1
- `lib/agentic_web/live/agent_live/show.ex` - Added Commerce Settings card with Stripe credential dropdown and mode selector; update-stripe-settings event handler; Stripe credentials loaded in mount and reload

## Decisions Made
- Unified tool collection pattern avoids Pitfall 1 (dual-path complexity) from research -- single if/else instead of nested conditions
- stripe_credential_id stored in agent.settings matching existing embedding_credential_id pattern
- Two distinct tool names for LLM (create_payment_link, check_order_status) but both use type: "stripe" for registry dispatch
- Stripe mode defaults to "test" when not explicitly set in agent settings
- Used list_credentials_by_provider/2 for efficient Stripe credential loading (no client-side filtering needed)

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- AIAssistant fully wired for Stripe commerce tools when agent has stripe_credential_id
- Agent detail page provides UI for configuring Stripe credentials and mode
- Ready for Plan 04 (BANT template and AI Extract config)
- No blockers

---
*Phase: 13-commerce-agents*
*Completed: 2026-01-27*
