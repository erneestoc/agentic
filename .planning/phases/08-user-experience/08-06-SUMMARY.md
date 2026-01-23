---
phase: "08"
plan: "06"
subsystem: "workflow-builder-ui"
tags: ["variable-picker", "upstream-variables", "dag-traversal", "liveview-component"]
dependency-graph:
  requires: ["08-01", "08-02"]
  provides: ["variable-picker-component", "upstream-variable-computation"]
  affects: ["workflow-builder"]
tech-stack:
  added: []
  patterns: ["bfs-graph-traversal", "live-component-messaging", "dropdown-search"]
key-files:
  created:
    - "lib/agentic_web/live/workflow_live/variable_picker_component.ex"
  modified:
    - "lib/agentic_web/live/workflow_live/builder.ex"
    - "lib/agentic_web/live/workflow_live/node_config_component.ex"
decisions:
  - id: "upstream-bfs"
    choice: "BFS traversal for upstream node discovery"
    rationale: "BFS ensures all reachable nodes are found without infinite loops"
  - id: "variable-append"
    choice: "Append selected variable to field value"
    rationale: "User may want to combine variables with existing text"
  - id: "message-to-parent"
    choice: "Send variable_selected to parent LiveView, not component"
    rationale: "LiveComponents don't have handle_info; parent manages state"
metrics:
  duration: "4.5min"
  completed: "2026-01-23"
---

# Phase 8 Plan 6: Variable Picker Summary

DAG-aware variable picker dropdown for browsing and inserting upstream node outputs into node configuration fields.

## What Was Built

### Task 1: Upstream Variable Computation (f4ccf7d)

Added graph traversal functions to Builder to compute variables available from upstream nodes.

**Key implementation:**
- `compute_upstream_variables/3` - Traverses DAG backwards to find all reachable nodes, extracts their defined outputs from NodeTypes
- `get_upstream_nodes/3` - Builds reverse adjacency map and performs BFS backwards through edges
- `bfs_upstream/3` - Recursive BFS helper using MapSet for visited tracking

**Integration:**
- `select_node` handler now computes upstream variables when a node is selected
- Variables passed to NodeConfigComponent via `upstream_variables` assign

### Task 2: VariablePickerComponent (ef20416)

Created searchable dropdown component for variable insertion.

**Component features:**
- Toggle button with `hero-variable` icon
- Search filter by variable path or node name (case-insensitive)
- Empty state message when no upstream variables available
- Click-away to close dropdown
- Displays `{{node.output}}` syntax with source node info

**NodeConfigComponent integration:**
- Variable picker added to `:string`, `:text`, and `:textarea` field types
- Positioned inline with text inputs, above textareas
- Only shown when upstream variables exist

**Message handling:**
- VariablePickerComponent sends `{:variable_selected, field_id, variable_text}` to parent
- Builder receives message and updates node config with appended variable
- Persists updated config to database immediately

## Technical Details

### Variable Structure
```elixir
%{
  path: "Webhook Trigger.data",
  node_name: "Webhook Trigger",
  node_type: "trigger_webhook",
  output_name: "data",
  description: "Output from Webhook Trigger"
}
```

### Graph Traversal
Reverse edges are computed once per selection, then BFS discovers all reachable source nodes. The target node itself is excluded from results.

## Verification

- [x] `mix compile` succeeds with no new warnings
- [x] Upstream variables computed from DAG traversal
- [x] VariablePickerComponent renders searchable dropdown
- [x] Selecting variable inserts `{{path}}` syntax
- [x] Text and textarea fields show picker button when variables available
- [x] Empty state shown when no upstream nodes connected

## Files Changed

| File | Changes |
|------|---------|
| `lib/agentic_web/live/workflow_live/variable_picker_component.ex` | Created - searchable dropdown component |
| `lib/agentic_web/live/workflow_live/builder.ex` | Added upstream computation, variable_selected handler |
| `lib/agentic_web/live/workflow_live/node_config_component.ex` | Integrated picker into field renderers |

## Commits

| Hash | Description |
|------|-------------|
| f4ccf7d | Add upstream variable computation to Builder |
| ef20416 | Create VariablePickerComponent and integrate into node config |

## Deviations from Plan

None - plan executed exactly as written.

## Next Steps

This completes the Variable Picker feature for Phase 8 User Experience. Users can now browse and insert variables from upstream nodes when configuring workflow nodes.
