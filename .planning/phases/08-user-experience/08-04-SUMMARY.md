---
phase: "08"
plan: "04"
subsystem: user-experience
tags: [testing, dry-run, trace, liveview, workflow-execution]
dependency-graph:
  requires: ["08-01"]
  provides: ["workflow-testing", "dry-run-execution", "step-trace"]
  affects: []
tech-stack:
  added: []
  patterns: ["send_update for live_component communication", "assign_new for state preservation"]
key-files:
  created:
    - lib/agentic/workflows/executor.ex
    - lib/agentic_web/live/workflow_live/test_panel_component.ex
  modified:
    - lib/agentic_web/live/workflow_live/builder.ex
    - lib/agentic_web/live/workflow_live/node_config_component.ex
decisions:
  - key: executor-module-location
    choice: "Create separate Agentic.Workflows.Executor module"
    why: "Direct synchronous execution for testing, separate from Oban-based WorkflowExecutor"
  - key: dry-run-external-only
    choice: "Only external action nodes simulated in dry_run mode"
    why: "Users want to see actual AI responses; only HTTP/messaging nodes have side effects"
  - key: single-update-function
    choice: "TestPanelComponent.update/2 uses single function head with Map.has_key?"
    why: "Per user requirement to avoid multiple pattern-matched function heads"
metrics:
  duration: 5min
  completed: 2026-01-23
---

# Phase 08 Plan 04: Workflow Testing Summary

Workflow testing with dry run support, step-by-step trace results, and test case save/load.

## What Was Built

### Executor Module (lib/agentic/workflows/executor.ex)
Direct workflow executor for synchronous testing:
- `execute/2` function accepts workflow and context with options
- `dry_run: true` simulates external action nodes (http_request, send_whatsapp, send_email, send_sms, send_slack, mcp_tool)
- `trace: true` collects `{node_id, node_name, status, output}` tuples for each node
- Returns `{:ok, %{result: context, trace: trace_list}}` when trace enabled
- Full DAG traversal with merge node synchronization support

### TestPanelComponent (lib/agentic_web/live/workflow_live/test_panel_component.ex)
Test panel UI integrated into workflow builder:
- JSON textarea for test input data
- Dry run toggle (defaults to true for safe testing)
- Run Test button triggers execution
- Collapsible results showing each node's output
- "simulated" badge for dry run external actions
- Save test cases with name for reuse
- Load saved test cases from dropdown
- Single `update/2` function head with `Map.has_key?` checks for results/error handling

### Builder Integration
- Test button in navbar toggles test panel
- `handle_info({:run_workflow_test, ...})` executes workflow via Executor
- `send_update(TestPanelComponent, id: "test-panel", results: results)` pushes results to component
- Test panel shows as right sidebar (w-80)

## Key Implementation Patterns

### Dry Run Simulation
External action nodes return simulated results:
```elixir
{:ok, %{
  simulated: true,
  would_call: url,
  method: method,
  message: "HTTP request simulated in dry run mode"
}}
```

### Trace Collection
Each node adds to trace via `add_to_trace/4`:
```elixir
trace = [{node.id, node.name, :ok, output} | trace]
```

### send_update Pattern
Parent LiveView pushes results to live_component:
```elixir
send_update(AgenticWeb.WorkflowLive.TestPanelComponent,
  id: "test-panel",
  workflow: socket.assigns.workflow,
  results: results
)
```

### assign_new for State Preservation
Component preserves existing state on update:
```elixir
socket
|> assign_new(:test_input, fn -> "{}" end)
|> assign_new(:dry_run, fn -> true end)
```

## Commits

1. `55e17bf` - feat(08-04): add dry_run and trace support to workflow executor
2. `df2c436` - feat(08-04): create TestPanelComponent and integrate into Builder

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Fixed render_field/5 arity in NodeConfigComponent**
- **Found during:** Task 1 compilation
- **Issue:** render_field calls had 5 arguments but functions only accepted 4
- **Fix:** Added 5th parameter `_upstream_variables` to all render_field function heads
- **Files modified:** lib/agentic_web/live/workflow_live/node_config_component.ex
- **Commit:** 55e17bf

## Success Criteria Verification

- [x] Executor accepts dry_run: true and trace: true in context
- [x] External action nodes return simulated results in dry_run mode
- [x] Trace mode collects {node_id, node_name, status, output} for each node
- [x] TestPanelComponent renders JSON input textarea, dry run toggle, run button
- [x] TestPanelComponent.update/2 uses single function head with Map.has_key? checks
- [x] TestPanelComponent.update/2 preserves existing assigns via assign_new for defaults
- [x] TestPanelComponent.update/2 conditionally updates results/error only when present in assigns
- [x] Builder uses send_update(TestPanelComponent, id: "test-panel", results: results)
- [x] Results display shows each node output in collapsible sections
- [x] Test cases can be saved and loaded from dropdown
