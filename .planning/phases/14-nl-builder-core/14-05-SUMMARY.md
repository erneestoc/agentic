---
phase: 14-nl-builder-core
plan: 05
title: "Agent Wiring"
status: complete
started: 2026-01-29T01:35:14Z
completed: 2026-01-29T01:37:10Z
duration_minutes: 2

subsystem: nl-builder
tags: [agent, llm, workflow-generation, tool-execution]

dependency_graph:
  requires:
    - "14-03 (manipulation tools)"
    - "14-04 (chat interface)"
  provides:
    - "Real AI-powered workflow generation"
    - "NL Builder Agent module"
    - "ToolRegistry nl_builder dispatch"
  affects:
    - "Future: streaming support"
    - "Future: conversation memory"

tech_stack:
  added: []
  patterns:
    - "AgentLoop for ReAct-style execution"
    - "Process dictionary for workflow_id tracking"
    - "Tool type dispatch via ToolRegistry"

key_files:
  created:
    - lib/agentic/nl_builder/agent.ex
  modified:
    - lib/agentic/agents/tool_registry.ex
    - lib/agentic_web/live/create_live.ex

commits:
  - hash: 1f410a1
    type: feat
    scope: 14-05
    message: "add NL Builder Agent module"
  - hash: 73d10cf
    type: feat
    scope: 14-05
    message: "register nl_builder tool type in ToolRegistry"
  - hash: d38c665
    type: feat
    scope: 14-05
    message: "wire CreateLive to NL Builder Agent"

decisions:
  - decision: "Use Process dictionary for workflow_id tracking"
    rationale: "Isolated per request, cleaned up after completion"
    affects: "Agent tool execution flow"
  - decision: "Use credential.provider field (not type)"
    rationale: "Matches existing credential schema"
    affects: "LLM provider selection"

metrics:
  tasks_completed: 3
  tasks_total: 3
  test_count: 78
  test_failures: 0
---

# Phase 14 Plan 05: Agent Wiring Summary

## One-liner
NL Builder Agent wired to CreateLive with ReAct-style AgentLoop for real AI-powered workflow generation

## What Was Built

### 1. NL Builder Agent Module (`lib/agentic/nl_builder/agent.ex`)
- **run/3** function that orchestrates AI workflow generation
- System prompt with workflow building guidelines
- Builds tool definitions from NLBuilder.Tools
- Uses AgentLoop.run_with_config for ReAct-style execution
- Tracks workflow_id via Process dictionary
- Auto-detects LLM credential from organization

### 2. ToolRegistry Integration
- Added `nl_builder` to `@tool_types` list
- Added `execute_nl_builder_tool/2` dispatch function
- Delegates to `NLBuilder.Agent.execute_tool/3`

### 3. CreateLive Wiring
- Replaced placeholder `generate_ai_response` with real agent call
- Builds conversation history for multi-turn context
- Returns `{:ok, response, workflow_id}` tuple for UI handling

## Architecture

```
User Input -> CreateLive -> NLBuilderAgent.run
                              |
                              v
                        AgentLoop.run_with_config
                              |
                              v
                        LLM API (OpenAI/Anthropic)
                              |
                              v
                        Tool Calls (if any)
                              |
                              v
                        ToolRegistry.execute_tools
                              |
                              v
                        NLBuilder.Agent.execute_tool
                              |
                              v
                        NLBuilder.Tools.execute
                              |
                              v
                        Workflow created/modified
```

## Key Design Decisions

1. **Process Dictionary for workflow_id**: Chosen because it's isolated per request and automatically cleaned up, avoiding the need to thread state through multiple function calls.

2. **AgentLoop with max_iterations=15**: Higher than default (10) to allow complex workflow construction that may require multiple tool calls.

3. **Credential Auto-Detection**: Agent finds first OpenAI/Anthropic/openai_compatible credential from organization, with option to specify credential_id.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Used credential.provider instead of credential.type**
- **Found during:** Task 1
- **Issue:** Plan used `credential.type` but actual schema has `credential.provider`
- **Fix:** Changed to `credential.provider` in filtering and provider selection
- **Files modified:** lib/agentic/nl_builder/agent.ex

## Verification

1. `mix compile` - PASS (no errors)
2. `mix test test/agentic/nl_builder/` - PASS (44 tests)
3. `mix test test/agentic/agents/tool_registry_test.exs` - PASS (34 tests)

## Next Phase Readiness

**Ready for manual testing:**
1. Navigate to /create
2. Type workflow description (e.g., "Create a webhook that sends data to Slack")
3. AI should call tools to build the workflow
4. "View Workflow" button should appear with workflow_id
5. Click to navigate to workflow editor
6. Verify workflow persists correctly

**Dependencies satisfied:**
- Discovery tools (14-01)
- Streaming infrastructure (14-02)
- Manipulation tools (14-03)
- Chat interface (14-04)

**Future enhancements:**
- Streaming token display (currently batched)
- Conversation persistence across sessions
- Multi-workflow session support
