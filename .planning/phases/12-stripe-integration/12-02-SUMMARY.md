---
phase: 12-stripe-integration
plan: 02
subsystem: payments
tags: [stripe, payment-link, workflow-node, node-processor, tool-registry, elixir]

# Dependency graph
requires:
  - phase: 12-01
    provides: Stripe adapter with create_payment_link/2 and credential provider
provides:
  - create_payment_link workflow node type with config schema
  - CreatePaymentLink node processor with template resolution
  - Processor dispatch in both WorkflowExecutor and Executor
  - "stripe" tool type in agent ToolRegistry
  - Dry-run simulation for create_payment_link nodes
affects: [12-03 (webhook triggers payment link nodes), 12-04 (Stripe AI tool uses same adapter)]

# Tech tracking
tech-stack:
  added: []
  patterns: [template resolution in node processors, dual-executor dispatch, tool registry extension]

key-files:
  created:
    - lib/agentic/executions/node_processors/create_payment_link.ex
  modified:
    - lib/agentic/workflows/node_types.ex
    - lib/agentic/workers/workflow_executor.ex
    - lib/agentic/workflows/executor.ex
    - lib/agentic/agents/tool_registry.ex

key-decisions:
  - "Template resolution in line items using {{variable}} syntax matching HTTPRequest pattern"
  - "Stripe mode from context key __stripe_mode__ defaulting to test"
  - "Stripe tool registry supports action-based dispatch (action: create_payment_link)"

patterns-established:
  - "CreatePaymentLink processor: parse line_items JSON, resolve templates, call adapter"
  - "Stripe tool type in ToolRegistry with credential-based execution"

# Metrics
duration: 4min
completed: 2026-01-26
---

# Phase 12 Plan 02: Payment Link Workflow Node Summary

**CreatePaymentLink node processor with template resolution, dual-executor dispatch, and stripe tool type in agent registry**

## Performance

- **Duration:** 4 min
- **Started:** 2026-01-26T09:40:34Z
- **Completed:** 2026-01-26T09:44:41Z
- **Tasks:** 2
- **Files created:** 1
- **Files modified:** 4

## Accomplishments
- Created CreatePaymentLink node processor implementing Behaviour with template resolution for line items and metadata
- Added create_payment_link to node_types.ex with full config_schema (credential_id, line_items, currency, metadata, success_url)
- Wired processor dispatch in both WorkflowExecutor (Oban worker) and Executor (direct/dry-run)
- Added create_payment_link to @external_action_nodes for dry-run simulation
- Added "stripe" tool type to ToolRegistry with execute_stripe_tool/3 dispatching to Stripe adapter
- Added dry-run simulate_node clause for create_payment_link

## Task Commits

Each task was committed atomically:

1. **Task 1: Create Payment Link node processor and type definition** - `33eb353` (feat)
2. **Task 2: Wire processor dispatch and add Stripe tool to registry** - `b2cab47` (feat)

## Files Created/Modified
- `lib/agentic/executions/node_processors/create_payment_link.ex` - Node processor with template resolution and Stripe adapter call
- `lib/agentic/workflows/node_types.ex` - Added create_payment_link node type with config_schema
- `lib/agentic/workers/workflow_executor.ex` - Added get_processor dispatch for create_payment_link
- `lib/agentic/workflows/executor.ex` - Added dispatch, @external_action_nodes entry, and simulate_node clause
- `lib/agentic/agents/tool_registry.ex` - Added "stripe" tool type with validation and execution

## Decisions Made
- Template resolution uses `{{variable}}` syntax with nested dot-path support, matching HTTPRequest processor pattern
- Stripe mode is read from workflow context key `__stripe_mode__`, defaulting to "test" for safety
- Tool registry stripe execution uses action-based dispatch (`"action" => "create_payment_link"`) for future extensibility
- Line items can be provided as JSON string or list, parsed at runtime

## Deviations from Plan

None - plan executed exactly as written.

## Next Phase Readiness
- Payment Link node ready for webhook-triggered workflows (12-03)
- Stripe tool type ready for AI agent commerce tools (12-04)
- No blockers for next plans

---
*Phase: 12-stripe-integration*
*Completed: 2026-01-26*
