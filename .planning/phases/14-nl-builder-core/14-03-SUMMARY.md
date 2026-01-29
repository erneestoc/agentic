---
phase: 14-nl-builder-core
plan: 03
subsystem: nl-builder
tags: [tools, workflow-manipulation, ai-agent]
completed: 2026-01-29
duration: 3 min

dependency-graph:
  requires: [14-01]
  provides: [manipulation-tools, workflow-building-api]
  affects: [14-04, 14-05]

tech-stack:
  added: []
  patterns: [tool-execution-dispatch, auto-layout-positioning, config-merging]

key-files:
  created: []
  modified:
    - lib/agentic/nl_builder/tools.ex
    - test/agentic/nl_builder/tools_test.exs

decisions:
  - id: auto-layout-by-category
    choice: Position nodes by category (trigger=100, ai/logic/transform=400, action=700)
    rationale: Provides sensible defaults without requiring explicit positioning
  - id: config-merge-strategy
    choice: Merge new config with existing (not replace)
    rationale: Allows incremental config updates without losing prior settings

metrics:
  tests-added: 28
  test-total: 44
---

# Phase 14 Plan 03: Workflow Manipulation Tools Summary

JWT auth with refresh rotation using jose library

## One-liner

Workflow manipulation tools enabling AI agent to programmatically create workflows, add nodes, connect edges, and configure settings

## What Was Built

Added workflow manipulation tools to the NL Builder tools module. These tools allow the AI agent to programmatically construct workflows by:

1. **manipulation_tool_definitions/0** - 5 new tool definitions:
   - `create_workflow` - Creates new workflow with name/description
   - `add_node` - Adds node to workflow with auto-layout positioning
   - `connect_nodes` - Creates edges between nodes
   - `update_node_config` - Updates node config (merge strategy)
   - `get_workflow_summary` - Returns complete workflow structure

2. **all_tool_definitions/0** - Combines discovery (3) + manipulation (5) = 8 total tools

3. **Updated execute/3** - Dispatches manipulation tool calls to implementations

4. **Private implementations** with:
   - Auto-layout positioning based on node category
   - Config merging for incremental updates
   - Changeset error formatting for user-friendly errors
   - Proper error handling for missing resources

## Commits

| Hash | Type | Description |
|------|------|-------------|
| ba52278 | feat | Add manipulation tool definitions |
| 73df5c9 | test | Add manipulation tool tests |

## Test Results

```
44 tests, 0 failures
```

- **28 new tests** added for manipulation tools
- Tests cover: success paths, error paths, auto-positioning, config merging

## Key Implementation Details

### Auto-Layout Positioning
```elixir
x = case NodeTypes.get(node_type)[:category] do
  :trigger -> 100    # Left side
  :ai -> 400         # Middle
  :logic -> 400      # Middle
  :transform -> 400  # Middle
  :action -> 700     # Right side
  _ -> 400
end
y = 100 + existing_count * 150  # Stack vertically
```

### Config Merge Strategy
```elixir
merged_config = Map.merge(node.config || %{}, stringify_keys(new_config))
```

## Deviations from Plan

None - plan executed exactly as written.

## Next Phase Readiness

**Ready for:**
- Plan 14-04: CreateLive chat interface can now use manipulation tools
- Plan 14-05: Complete NL Builder integration with streaming + tools

**Dependencies provided:**
- `Tools.all_tool_definitions/0` for LLM function calling
- `Tools.execute/3` for tool result handling
