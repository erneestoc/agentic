---
phase: 04-mcp-integration
plan: 02
subsystem: mcp
tags: [mcp, hermes_mcp, tools, workflow, node-processor]

# Dependency graph
requires:
  - phase: 04-01
    provides: MCP client infrastructure, ServerConfig, ConnectionManager
provides:
  - list_tools function for tool discovery
  - call_tool function for tool execution
  - mcp_tool node type definition
  - MCPTool node processor
  - Workflow executor routing for mcp_tool
affects: [05-live-builder, workflow-editor, tool-selection-ui]

# Tech tracking
tech-stack:
  added: []
  patterns:
    - MCP tool call with timeout and error handling
    - Dynamic select options for MCP servers and tools
    - Variable interpolation in JSON arguments

key-files:
  created:
    - lib/agentic/executions/node_processors/mcp_tool.ex
  modified:
    - lib/agentic/mcp.ex
    - lib/agentic/workflows/node_types.ex
    - lib/agentic/workers/workflow_executor.ex

key-decisions:
  - "Fresh tool discovery (no caching) per CONTEXT.md"
  - "Use Hermes.Client.Base functions with PID for dynamic client lookup"
  - "MCP tool categorized as :action in node types"
  - "on_error: continue returns {:ok, %{skipped: true}} pattern"

patterns-established:
  - "MCP tool calls use server PID from ConnectionManager.get_or_start_client"
  - "Variable interpolation via {{path.to.value}} regex replacement"
  - "Domain errors checked via is_error flag from Hermes.MCP.Response"

# Metrics
duration: 2min
completed: 2026-01-23
---

# Phase 04 Plan 02: MCP Tool Nodes Summary

**MCP tool discovery and execution via list_tools/call_tool functions, mcp_tool node type, and MCPTool processor with configurable timeout and error handling**

## Performance

- **Duration:** 2 min
- **Started:** 2026-01-23T16:04:02Z
- **Completed:** 2026-01-23T16:06:29Z
- **Tasks:** 3
- **Files modified:** 4

## Accomplishments

- list_tools and call_tool functions for MCP server interaction
- mcp_tool node type with dynamic server/tool selection and configurable timeout
- MCPTool processor with variable interpolation and on_error handling
- Workflow executor routing for mcp_tool nodes

## Task Commits

Each task was committed atomically:

1. **Task 1: Add tool discovery and execution to MCP context** - `a93793e` (feat)
2. **Task 2: Add mcp_tool node type and processor** - `a359f08` (feat)
3. **Task 3: Wire MCP tool processor into workflow executor** - `caebcc8` (feat)

## Files Created/Modified

- `lib/agentic/mcp.ex` - Added list_tools/2 and call_tool/4 with normalization helpers
- `lib/agentic/workflows/node_types.ex` - Added mcp_tool node type definition
- `lib/agentic/executions/node_processors/mcp_tool.ex` - MCP tool processor implementing Behaviour
- `lib/agentic/workers/workflow_executor.ex` - Added mcp_tool routing in get_processor/1

## Decisions Made

- **Fresh discovery:** list_tools returns fresh results each call, no caching per CONTEXT.md
- **Base client API:** Used Hermes.Client.Base.list_tools/2 and call_tool/4 with explicit PID for dynamic client lookup (Client module methods require module name)
- **Node category:** mcp_tool is :action category (external tool calls, not AI)
- **Error handling:** on_error: "continue" returns {:ok, %{skipped: true, error: reason}} allowing workflow to proceed

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- MCP integration complete: server config, client management, tool discovery, tool execution
- Ready for Phase 05 (Live Builder) to expose MCP tool node in workflow editor
- Tool selection UI will need to call list_tools for dynamic options

---
*Phase: 04-mcp-integration*
*Completed: 2026-01-23*
