---
phase: 04-mcp-integration
plan: 01
status: complete
completed: 2026-01-23

metrics:
  duration: 3min
  tasks: 3/3

subsystem: mcp-infrastructure
tags: [mcp, hermes, dynamic-supervisor, ecto]

dependency-graph:
  requires: [01-foundation-hardening]
  provides: [mcp-server-config, mcp-client-management, mcp-context]
  affects: [04-02-tool-discovery, 04-03-mcp-node]

tech-stack:
  added: [hermes_mcp ~> 0.14.1, peri ~> 0.6.2]
  patterns: [dynamic-supervisor, registry-lookup, connectivity-validation]

key-files:
  created:
    - lib/agentic/mcp/server_config.ex
    - lib/agentic/mcp/client.ex
    - lib/agentic/mcp/connection_manager.ex
    - lib/agentic/mcp.ex
    - priv/repo/migrations/20260123085912_create_mcp_servers.exs
  modified:
    - mix.exs
    - mix.lock
    - lib/agentic/application.ex

decisions:
  - id: mcp-transport-types
    choice: Support stdio and http transports
    reason: Match hermes_mcp capabilities and MCP spec transports
  - id: mcp-client-naming
    choice: Use Registry via-tuple for client/transport naming
    reason: Enables lookup by server ID and supports distributed scenarios
  - id: connectivity-validation
    choice: Validate on create/update, expose without-validation for testing
    reason: Per CONTEXT.md decision, plus testing flexibility
---

# Phase 04 Plan 01: MCP Client Infrastructure Summary

**One-liner:** MCP client infrastructure with hermes_mcp, DynamicSupervisor process management, and connectivity-validated CRUD operations

## What Was Built

Added MCP (Model Context Protocol) client infrastructure to enable workflows to connect to external tool servers.

**Core components:**

1. **ServerConfig schema** - Stores MCP server connection details:
   - Supports stdio (local command) and http (remote URL) transports
   - Transport-specific config validation (command for stdio, url for http)
   - Organization-scoped with optional workflow-specific overrides
   - Unique constraint on (organization_id, name)

2. **Client module** - Hermes.Client wrapper:
   - Defines client identity for MCP protocol
   - Uses protocol version 2025-03-26

3. **ConnectionManager** - DynamicSupervisor for client lifecycle:
   - Starts/stops client processes per server config
   - Registry-based lookup by server ID
   - Temporary restart strategy (clients don't auto-restart)

4. **MCP context** - CRUD operations:
   - list_servers/2 with workflow scope filtering
   - Connectivity validation on create/update
   - Client process cleanup on delete

## Key Implementation Details

**Transport configuration:**
```elixir
# STDIO transport
%{transport_type: "stdio", config: %{"command" => "npx", "args" => ["-y", "@modelcontextprotocol/server-filesystem"]}}

# HTTP transport
%{transport_type: "http", config: %{"url" => "http://localhost:8000/mcp"}, auth_token: "secret"}
```

**Client process naming uses via-tuple:**
```elixir
{:via, Registry, {Agentic.MCP.ClientRegistry, server.id}}
```

**Connectivity validation attempts list_tools with 10s timeout** - validates server is reachable and responding to MCP protocol.

## Deviations from Plan

None - plan executed exactly as written.

## Commits

| Hash | Type | Description |
|------|------|-------------|
| a73a296 | feat | Add hermes_mcp dependency and MCP server schema |
| cd571d0 | feat | Add MCP connection manager and client wrapper |
| 52ac052 | feat | Add MCP context module with CRUD operations |

## Files Changed

```
lib/agentic/mcp/
  server_config.ex      # Ecto schema for MCP server configs
  client.ex             # Hermes.Client wrapper module
  connection_manager.ex # DynamicSupervisor for client processes
lib/agentic/mcp.ex      # Context module with CRUD
lib/agentic/application.ex  # Added registry and supervisor
mix.exs                 # Added hermes_mcp dependency
priv/repo/migrations/20260123085912_create_mcp_servers.exs
```

## Verification

- [x] `mix compile --warnings-as-errors` passes
- [x] `mix ecto.migrate` shows migrations up
- [x] hermes_mcp 0.14.1 in deps
- [x] Application starts cleanly
- [x] MCP context exports all required functions

## Next Phase Readiness

Plan 02 (Tool Discovery) can now:
- Query ServerConfig for configured MCP servers
- Use ConnectionManager.get_or_start_client/1 to connect
- Use Client.list_tools/1 to discover available tools
- Build UI for tool selection in workflow editor
