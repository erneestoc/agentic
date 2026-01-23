# Phase 4: MCP Integration - Research

**Researched:** 2026-01-23
**Domain:** Model Context Protocol (MCP) client implementation in Elixir
**Confidence:** HIGH

## Summary

This research investigates implementing MCP (Model Context Protocol) client capabilities in Elixir/Phoenix to enable workflows to connect to external MCP servers and execute tools. The MCP specification defines a JSON-RPC 2.0 based protocol with two primary transport types: STDIO (for local processes) and Streamable HTTP (for remote servers).

The Elixir ecosystem has mature MCP libraries. **hermes_mcp** (v0.14.1) is the established library from CloudWalk, and **anubis_mcp** (v0.17.0) is an actively maintained fork. Both provide complete client implementations with GenServer-based connection management, transport abstraction, and tool calling APIs. Given the user decision to support both STDIO and HTTP transports, hermes_mcp is the recommended choice as it is well-documented and production-tested.

Key implementation concerns include: dynamic client process management (one client per MCP server connection), timeout handling (MCP has known ecosystem-wide timeout challenges), and proper process supervision for STDIO transports that spawn external processes.

**Primary recommendation:** Use `hermes_mcp ~> 0.14.1` with a DynamicSupervisor-based connection manager to handle multiple MCP server connections, implementing per-node configurable timeouts via the library's built-in timeout option.

## Standard Stack

The established libraries/tools for this domain:

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| hermes_mcp | ~> 0.14.1 | MCP client implementation | Official Elixir MCP SDK with complete protocol support, GenServer-based lifecycle, transport abstraction |
| finch | ~> 0.19 | HTTP client (hermes_mcp dependency) | High-performance HTTP/2 client, required by hermes_mcp for HTTP transport |
| peri | ~> 0.4 | Schema validation (hermes_mcp dependency) | Used internally by hermes_mcp for option parsing |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| gun | ~> 2.2 | WebSocket/HTTP2 client | Only if using WebSocket transport (optional hermes_mcp dep) |
| jason | ~> 1.2 | JSON encoding/decoding | Already in project deps, used for JSON-RPC messages |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| hermes_mcp | anubis_mcp ~> 0.17.0 | Fork with LGPL-3.0 license, slightly newer (0.17 vs 0.14), but less documentation; hermes_mcp has MIT license |
| hermes_mcp | Custom implementation | Would require implementing JSON-RPC 2.0, transport management, protocol lifecycle; not recommended |

**Installation:**
```elixir
# In mix.exs deps
{:hermes_mcp, "~> 0.14.1"}
```

## Architecture Patterns

### Recommended Project Structure
```
lib/agentic/
├── mcp/                           # MCP client infrastructure
│   ├── connection_manager.ex      # DynamicSupervisor for MCP client processes
│   ├── client.ex                  # Hermes.Client wrapper with org context
│   ├── server_config.ex           # MCP server configuration schema/Ecto
│   └── tool_discovery.ex          # Tool listing and caching (optional)
├── executions/
│   └── node_processors/
│       └── mcp_tool.ex            # Node processor for MCP tool execution
├── integrations/
│   └── mcp_server.ex              # MCP server as Integration type (Ecto schema)
└── workflows/
    └── node_types.ex              # Add mcp_tool node type definition
```

### Pattern 1: Dynamic Client Process Management
**What:** Use DynamicSupervisor to manage MCP client processes per server connection
**When to use:** Multiple MCP servers can be configured, workflows need to connect to different servers
**Example:**
```elixir
# Source: Elixir DynamicSupervisor + hermes_mcp patterns
defmodule Agentic.MCP.ConnectionManager do
  use DynamicSupervisor

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end

  def get_or_start_client(server_config) do
    name = client_name(server_config.id)

    case Registry.lookup(Agentic.MCP.Registry, server_config.id) do
      [{pid, _}] -> {:ok, pid}
      [] -> start_client(server_config, name)
    end
  end

  defp start_client(server_config, name) do
    transport = build_transport(server_config)
    child_spec = {Agentic.MCP.Client,
      transport: transport,
      name: {:via, Registry, {Agentic.MCP.Registry, server_config.id}}}

    DynamicSupervisor.start_child(__MODULE__, child_spec)
  end

  defp build_transport(%{transport_type: "stdio"} = config) do
    {:stdio, command: config.command, args: config.args || []}
  end

  defp build_transport(%{transport_type: "http"} = config) do
    {:streamable_http, base_url: config.base_url}
  end
end
```

### Pattern 2: Hermes Client Module Definition
**What:** Define client module with organization context and configurable options
**When to use:** Client initialization with proper protocol version and identity
**Example:**
```elixir
# Source: hermes_mcp documentation
defmodule Agentic.MCP.Client do
  use Hermes.Client,
    name: "Agentic",
    version: "1.0.0",
    protocol_version: "2025-03-26"
end

# Usage with timeout:
case Agentic.MCP.Client.call_tool("tool_name", %{param: "value"}, timeout: 60_000) do
  {:ok, %{is_error: false, result: result}} -> {:ok, result}
  {:ok, %{is_error: true, result: error}} -> {:error, {:tool_error, error}}
  {:error, error} -> {:error, {:protocol_error, error}}
end
```

### Pattern 3: Node Processor with Configurable Error Behavior
**What:** MCP tool node processor with per-node timeout and error handling configuration
**When to use:** Executing MCP tools as workflow nodes
**Example:**
```elixir
# Source: Existing node processor patterns in codebase
defmodule Agentic.Executions.NodeProcessors.MCPTool do
  @behaviour Agentic.Executions.NodeProcessors.Behaviour
  require Logger

  @default_timeout 30_000

  @impl true
  def execute(node, context) do
    config = node.config
    server_id = config["server_id"]
    tool_name = config["tool_name"]
    tool_params = render_params(config["params"] || %{}, context)
    timeout = config["timeout"] || @default_timeout
    on_error = config["on_error"] || "fail"  # "fail" or "skip"

    with {:ok, client} <- Agentic.MCP.ConnectionManager.get_or_start_client(server_id),
         {:ok, result} <- call_tool(client, tool_name, tool_params, timeout) do
      {:ok, %{result: result}}
    else
      {:error, reason} ->
        Logger.error("MCP tool execution failed: #{inspect(reason)}")
        handle_error(on_error, reason)
    end
  end

  defp call_tool(client, tool_name, params, timeout) do
    case Hermes.Client.call_tool(client, tool_name, params, timeout: timeout) do
      {:ok, %{is_error: false, result: result}} -> {:ok, result}
      {:ok, %{is_error: true, result: error}} -> {:error, {:tool_error, error}}
      {:error, error} -> {:error, error}
    end
  end

  defp handle_error("skip", _reason), do: :skip
  defp handle_error("fail", reason), do: {:error, reason}
end
```

### Anti-Patterns to Avoid
- **Global singleton client:** Don't create a single MCP client for all servers. Use DynamicSupervisor with per-server client processes.
- **Hardcoded timeouts:** Don't use fixed timeouts. MCP operations vary wildly in duration (simple queries: 1s, complex searches: 5+ minutes).
- **Silent error swallowing:** Don't suppress MCP errors. Surface them to workflow execution for proper handling.
- **Blocking initialization:** Don't validate MCP server connectivity synchronously during app startup. Do it lazily or in background tasks.

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| JSON-RPC 2.0 protocol | Custom JSON-RPC implementation | hermes_mcp | Protocol has subtle requirements (request ID correlation, error codes, batch handling) |
| STDIO process management | Raw Port.open | hermes_mcp STDIO transport | Handles buffered I/O, message framing, process lifecycle, exit detection |
| HTTP/SSE transport | Custom Req/Finch implementation | hermes_mcp streamable_http transport | Handles session management, reconnection, SSE parsing, protocol version headers |
| Protocol initialization | Manual initialize handshake | Hermes.Client | Capability negotiation, version matching, session management |
| Timeout coordination | GenServer.call timeout only | hermes_mcp with explicit timeout option | Library handles cancellation notification per MCP spec |

**Key insight:** MCP protocol implementation is deceptively complex. The spec includes capability negotiation, session management, reconnection semantics, and cancellation notifications. hermes_mcp abstracts all of this, and building custom solutions risks subtle protocol violations.

## Common Pitfalls

### Pitfall 1: Timeout Configuration Challenges
**What goes wrong:** MCP operations hang indefinitely or fail prematurely with default timeouts
**Why it happens:** MCP tools can take anywhere from milliseconds to several minutes. The ecosystem has well-documented timeout issues (TypeScript SDK issue #245, LM Studio complaints about fixed timeouts).
**How to avoid:** Make timeout configurable per-node. Use generous defaults (30s) with option for longer operations. Consider progress notification handling for very long operations.
**Warning signs:** Users complaining about "timeout" errors on complex tool calls; tools that work in testing but fail in production.

### Pitfall 2: STDIO stdout Corruption
**What goes wrong:** MCP server responses become unparseable or connection fails
**Why it happens:** MCP STDIO transport requires that ONLY valid JSON-RPC messages appear on stdout. Any print/debug/log statements to stdout corrupt the protocol stream.
**How to avoid:** When spawning STDIO servers, ensure the server logs to stderr, not stdout. Validate this during development. hermes_mcp handles the Elixir side correctly.
**Warning signs:** Random parse errors, truncated responses, "invalid JSON" errors from otherwise working servers.

### Pitfall 3: Process Lifecycle Leaks
**What goes wrong:** STDIO MCP server processes remain running after client terminates
**Why it happens:** If the Elixir VM exits abruptly or supervision isn't configured correctly, spawned processes may become orphaned.
**How to avoid:** Use hermes_mcp's built-in supervision (it uses Process.flag(:trap_exit, true) and proper terminate/2 handling). Configure shutdown timeouts in supervisor child_spec. Consider wrapper scripts per Elixir docs for belt-and-suspenders cleanup.
**Warning signs:** Zombie processes accumulating on server; resource exhaustion over time.

### Pitfall 4: Tool Schema Mismatch
**What goes wrong:** LLM generates invalid tool call parameters; tools fail with cryptic errors
**Why it happens:** Tool schemas may be ambiguous, overly complex, or use unsupported JSON Schema features.
**How to avoid:** Display full JSON schema in editor (per CONTEXT.md decision). Test tool schemas with actual LLM calls before production. Simplify schemas where possible.
**Warning signs:** High rate of tool call failures; LLM repeatedly calling wrong tools.

### Pitfall 5: Connection Validation at Wrong Time
**What goes wrong:** Invalid MCP server configs saved; workflows fail at execution time
**Why it happens:** Async validation or no validation allows bad configs through
**How to avoid:** Per CONTEXT.md decision: "Validate connectivity when saving config - attempt to connect and list tools; reject invalid configs". Do this synchronously in the changeset/creation flow.
**Warning signs:** Users surprised by workflow failures; configs that "look right" but don't work.

## Code Examples

Verified patterns from official sources:

### Tool Discovery
```elixir
# Source: hermes_mcp documentation
case MyApp.MCPClient.list_tools() do
  {:ok, %{result: %{"tools" => tools}}} ->
    Enum.map(tools, fn tool ->
      %{
        name: tool["name"],
        description: tool["description"],
        input_schema: tool["inputSchema"]
      }
    end)
  {:error, error} ->
    Logger.error("Failed to discover tools: #{inspect(error)}")
    []
end
```

### Tool Execution with Timeout
```elixir
# Source: hermes_mcp documentation
# Default timeout is 30 seconds; customize with timeout option
case Hermes.Client.call_tool(MyApp.MCPClient, "slow_tool", %{query: "complex"}, timeout: 300_000) do
  {:ok, %{is_error: false, result: result}} ->
    {:ok, result}
  {:ok, %{is_error: true, result: error}} ->
    {:error, {:tool_error, error["message"]}}
  {:error, {:transport_error, reason}} ->
    {:error, {:connection_failed, reason}}
  {:error, other} ->
    {:error, other}
end
```

### STDIO Transport Configuration
```elixir
# Source: hermes_mcp documentation + Revelry blog
children = [
  {MyApp.MCPClient,
   transport: {:stdio,
     command: "python",
     args: ["-m", "mcp_server_package", "--mode", "stdio"]}}
]
```

### Streamable HTTP Transport Configuration
```elixir
# Source: hermes_mcp documentation
children = [
  {MyApp.MCPClient,
   transport: {:streamable_http,
     base_url: "https://mcp.example.com"}}
]
```

### MCP Server Configuration Schema (Ecto)
```elixir
# Recommended schema for storing MCP server configs
defmodule Agentic.MCP.ServerConfig do
  use Ecto.Schema
  import Ecto.Changeset

  @transport_types ~w(stdio http)
  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "mcp_servers" do
    field :name, :string
    field :transport_type, :string  # "stdio" or "http"
    field :status, :string, default: "inactive"

    # STDIO transport fields
    field :command, :string
    field :args, {:array, :string}, default: []

    # HTTP transport fields
    field :base_url, :string
    field :auth_token, :string  # stored inline per CONTEXT.md decision

    belongs_to :organization, Agentic.Accounts.Organization
    belongs_to :workflow, Agentic.Workflows.Workflow  # optional, for workflow-specific overrides

    timestamps(type: :utc_datetime)
  end

  def changeset(config, attrs) do
    config
    |> cast(attrs, [:name, :transport_type, :status, :command, :args, :base_url, :auth_token, :organization_id, :workflow_id])
    |> validate_required([:name, :transport_type, :organization_id])
    |> validate_inclusion(:transport_type, @transport_types)
    |> validate_transport_fields()
  end

  defp validate_transport_fields(changeset) do
    case get_field(changeset, :transport_type) do
      "stdio" -> validate_required(changeset, [:command])
      "http" -> validate_required(changeset, [:base_url])
      _ -> changeset
    end
  end
end
```

### MCP Tool Node Type Definition
```elixir
# Addition to node_types.ex
"mcp_tool" => %{
  label: "MCP Tool",
  description: "Execute a tool from a connected MCP server.",
  category: :action,
  inputs: ["trigger"],
  outputs: ["result", "error"],
  config_schema: %{
    server_id: %{
      type: :select,
      label: "MCP Server",
      description: "Which MCP server to use",
      dynamic: :mcp_servers
    },
    tool_name: %{
      type: :select,
      label: "Tool",
      description: "Which tool to execute",
      dynamic: :mcp_tools  # Depends on selected server
    },
    params: %{
      type: :json,
      label: "Parameters",
      description: "Tool parameters (JSON). Use {{variable}} for dynamic values.",
      default: "{}"
    },
    timeout: %{
      type: :number,
      label: "Timeout (ms)",
      description: "Maximum time to wait for tool execution",
      default: 30000,
      min: 1000,
      max: 600000
    },
    on_error: %{
      type: :select,
      label: "On Error",
      description: "What to do if tool execution fails",
      options: ["Fail workflow", "Skip and continue"],
      default: "Fail workflow"
    }
  },
  defaults: %{
    name: "MCP Tool"
  }
}
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| HTTP+SSE transport | Streamable HTTP | MCP spec 2025-03-26 | Streamable HTTP is now the standard for remote connections; SSE is deprecated but supported for backwards compat |
| Fixed timeouts | Configurable/progress-aware timeouts | 2025 | Critical for complex tools; ecosystem learned hard lessons about timeout management |
| Single transport | Multi-transport support | 2025 | Clients should support both STDIO and HTTP for maximum compatibility |

**Deprecated/outdated:**
- **SSE-only transport:** Replaced by Streamable HTTP. Still supported for backwards compatibility but not recommended for new implementations.
- **Protocol version 2024-11-05:** Superseded by 2025-03-26 and 2025-11-25. Use latest protocol version.

## Open Questions

Things that couldn't be fully resolved:

1. **Streaming partial results to context**
   - What we know: CONTEXT.md mentions "Support streaming results if server supports it - stream partial results to context as they arrive". hermes_mcp supports SSE/streamable_http transport.
   - What's unclear: hermes_mcp documentation doesn't explicitly show a streaming callback API for partial tool results. The transport handles SSE, but tool call_tool appears to be request-response.
   - Recommendation: For v1, implement synchronous tool calls with full results. If streaming is critical, investigate hermes_mcp internals or consider contributing a streaming callback feature. Mark as "future enhancement" if blocking.

2. **Mid-run disconnection handling**
   - What we know: CONTEXT.md marks this as Claude's discretion. Connection failures can occur mid-execution.
   - What's unclear: Exact behavior when MCP server disconnects during tool execution.
   - Recommendation: Treat mid-run disconnection same as connection failure (per CONTEXT.md suggestion). Configure via on_error node setting. hermes_mcp will return an error tuple which the processor can handle.

3. **Tool display organization in editor**
   - What we know: CONTEXT.md marks this as Claude's discretion.
   - What's unclear: Whether flat list or grouped-by-server is better UX.
   - Recommendation: Start with grouped by server (more organized when multiple servers). Each server section shows its tools. Easy to flatten later if needed.

## Sources

### Primary (HIGH confidence)
- [hermes_mcp on Hex.pm](https://hex.pm/packages/hermes_mcp) - v0.14.1, dependencies, release info
- [MCP Transports Specification](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports) - Official STDIO and Streamable HTTP spec
- [Hermes.Client documentation](https://hexdocs.pm/hermes_mcp/Hermes.Client.html) - Module API, transport options, capabilities
- [hermes_mcp GitHub](https://github.com/cloudwalk/hermes-mcp) - Installation, client usage, examples

### Secondary (MEDIUM confidence)
- [Building an MCP Client in Elixir - Revelry](https://revelry.co/insights/building-an-mcp-client-in-elixir/) - Practical patterns, timeout advice, concurrent execution
- [Implementing MCP: Tips, Tricks and Pitfalls - NearForm](https://nearform.com/digital-community/implementing-model-context-protocol-mcp-tips-tricks-and-pitfalls/) - Common mistakes, STDIO corruption, schema issues
- [anubis_mcp on Hex.pm](https://hex.pm/packages/anubis_mcp) - v0.17.0, fork comparison
- [Elixir Forum - Anubis MCP discussion](https://elixirforum.com/t/anubis-formerly-hermes-mcp-model-context-protocol-implementation-for-elixir/71410) - Fork history, community feedback

### Tertiary (LOW confidence)
- [GitHub Issue - MCP Timeout Coordination](https://github.com/modelcontextprotocol/modelcontextprotocol/issues/1539) - Ecosystem-wide timeout challenges (useful context but implementation-specific)

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - hermes_mcp is well-documented, actively maintained, on hex.pm with clear versioning
- Architecture: HIGH - Patterns derived from hermes_mcp docs and established Elixir supervision practices
- Pitfalls: MEDIUM - Derived from multiple sources (NearForm blog, GitHub issues, community discussions); real-world validation recommended

**Research date:** 2026-01-23
**Valid until:** 30 days (MCP ecosystem is stabilizing; hermes_mcp releases are monthly)
