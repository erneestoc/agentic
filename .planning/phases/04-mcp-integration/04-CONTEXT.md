# Phase 4: MCP Integration - Context

**Gathered:** 2026-01-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Connect workflows to external tools exposed by MCP servers. Users configure MCP server connections, workflows discover available tools, and execute those tools as part of workflow runs. This phase covers the MCP client infrastructure and a workflow node to call MCP tools.

</domain>

<decisions>
## Implementation Decisions

### Connection setup
- Support two transport types: stdio (local processes) and HTTP (remote servers)
- Store auth tokens inline in MCP server configuration (not via credential system)
- Validate connectivity when saving config — attempt to connect and list tools; reject invalid configs
- Scope: Both org-level shared servers AND workflow-specific overrides

### Tool discovery UX
- No caching — discover tools fresh each time workflow editor loads
- If MCP server is unreachable during editing: show error, block tool selection (no stale data)
- Show full JSON schema for each tool's parameters in editor

### Execution behavior
- Timeout configurable per-node (each MCP tool node can set its own timeout)
- No retries — fail immediately on error; workflow handles retry logic if needed
- Support streaming results if server supports it — stream partial results to context as they arrive

### Error handling
- Connection failure behavior configurable per-node (fail workflow vs. skip and continue)
- Pass through raw errors from MCP server (no normalization)
- Verbose logging — log request/response payloads for debugging

### Claude's Discretion
- Tool display organization in editor (flat list vs. grouped by server)
- How MCP tool results map to workflow context (direct vs. wrapped)
- Mid-run disconnection handling (likely same as connection fail behavior)

</decisions>

<specifics>
## Specific Ideas

No specific requirements — open to standard approaches

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 04-mcp-integration*
*Context gathered: 2026-01-23*
