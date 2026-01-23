# Architecture Research: Agentic Workflow Platform Enhancement

**Domain:** Agentic workflow automation SaaS
**Researched:** 2026-01-22
**Confidence:** MEDIUM (MCP patterns HIGH, agentic patterns MEDIUM, integration patterns MEDIUM)

## Executive Summary

This research examines how to enhance an existing Elixir/Phoenix workflow automation platform with MCP client integration, agentic execution capabilities, and an extensible node system. The existing architecture provides strong foundations: DAG-based workflow engine, Oban for background jobs, GenServer-based ConversationServer, and a NodeProcessors.Behaviour pattern for pluggable execution.

Key architectural decisions:
1. **MCP Client**: Use Anubis MCP (hermes-mcp fork) with GenServer-per-connection pattern, integrating as a new tool source alongside existing HTTP/workflow tools
2. **Agentic Loop**: Extend ConversationServer with ReAct-style state machine, leveraging Oban Pro workflows for durable execution
3. **Node System**: Enhance existing NodeProcessors.Behaviour with registry pattern and capability declarations
4. **Context Management**: Layer short-term (GenServer state) and long-term (PostgreSQL + vector search) memory

## Current Architecture Analysis

### Existing Strengths to Leverage

```
                     Existing Architecture
┌─────────────────────────────────────────────────────────────────┐
│                        Phoenix LiveView                          │
│                    (Real-time UI updates)                        │
├─────────────────────────────────────────────────────────────────┤
│                        Phoenix PubSub                            │
│              (Execution broadcasts, message events)              │
├─────────────────────────────────────────────────────────────────┤
│  ┌─────────────────┐  ┌─────────────────┐  ┌────────────────┐  │
│  │ ConversationSvr │  │ WorkflowExecutor│  │ NodeProcessors │  │
│  │ (GenStateMachine)│  │   (Oban Worker) │  │  (Behaviour)   │  │
│  └────────┬────────┘  └────────┬────────┘  └───────┬────────┘  │
│           │                    │                    │           │
│           ▼                    ▼                    ▼           │
│  ┌─────────────────────────────────────────────────────────────┐│
│  │                    Context Map (per execution)               ││
│  │              Keyed by node_id with outputs                   ││
│  └─────────────────────────────────────────────────────────────┘│
├─────────────────────────────────────────────────────────────────┤
│                      LLM Adapter Layer                           │
│           (Anthropic, OpenAI Compatible providers)               │
├─────────────────────────────────────────────────────────────────┤
│                PostgreSQL (Ecto) + Oban Jobs                     │
└─────────────────────────────────────────────────────────────────┘
```

**Key patterns already in place:**
- `NodeProcessors.Behaviour` - `execute(node, context) :: {:ok, map()} | {:error, term()} | :skip`
- `ConversationServer` (GenStateMachine) with states: `:active`, `:processing`, `:waiting_input`, `:completed`
- Context map passed through DAG execution chain
- Tool execution within ConversationServer (HTTP tools, workflow triggers)
- PubSub for real-time updates

### Integration Points for Enhancement

| Component | Enhancement | Integration Pattern |
|-----------|-------------|---------------------|
| ConversationServer | Add MCP tool sources, agentic loop | Extend GenStateMachine states |
| NodeProcessors | Add AgentLoop, MCPTool processors | New behaviour implementations |
| WorkflowExecutor | Support for agentic node types | Processor routing addition |
| Tool model | MCP server connections as tools | New tool type: "mcp" |
| LLM module | Unified tool calling interface | Abstract over local + MCP tools |

## Recommended Architecture

### System Overview

```
┌─────────────────────────────────────────────────────────────────────────┐
│                          Phoenix Application                             │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  ┌───────────────────────────────────────────────────────────────────┐  │
│  │                        Tool Registry                               │  │
│  │   ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐         │  │
│  │   │  Local   │  │   HTTP   │  │   MCP    │  │ Workflow │         │  │
│  │   │ Functions│  │   APIs   │  │  Servers │  │ Triggers │         │  │
│  │   └────┬─────┘  └────┬─────┘  └────┬─────┘  └────┬─────┘         │  │
│  │        └──────────────┴──────────────┴──────────────┘             │  │
│  │                              │                                     │  │
│  │                    Unified Tool Interface                          │  │
│  └──────────────────────────────┬────────────────────────────────────┘  │
│                                 │                                        │
│  ┌──────────────────────────────┴────────────────────────────────────┐  │
│  │                      Agentic Execution Layer                       │  │
│  │  ┌─────────────────┐  ┌─────────────────┐  ┌──────────────────┐   │  │
│  │  │  AgentLoop      │  │ ConversationSvr │  │ MCPClientManager │   │  │
│  │  │  (Oban Worker)  │  │ (GenStateMachine)│  │   (GenServer)    │   │  │
│  │  └────────┬────────┘  └────────┬────────┘  └────────┬─────────┘   │  │
│  │           │                    │                     │             │  │
│  │           └────────────────────┴─────────────────────┘             │  │
│  │                              │                                     │  │
│  │                    Agentic State Machine                           │  │
│  │         (thinking -> tool_calling -> observing -> deciding)        │  │
│  └──────────────────────────────┬────────────────────────────────────┘  │
│                                 │                                        │
│  ┌──────────────────────────────┴────────────────────────────────────┐  │
│  │                      Memory & Context Layer                        │  │
│  │  ┌─────────────────┐  ┌─────────────────┐  ┌──────────────────┐   │  │
│  │  │ Short-term      │  │ Long-term       │  │ Execution        │   │  │
│  │  │ (GenServer)     │  │ (PostgreSQL+Vec)│  │ Context Map      │   │  │
│  │  └─────────────────┘  └─────────────────┘  └──────────────────┘   │  │
│  └───────────────────────────────────────────────────────────────────┘  │
│                                                                          │
│  ┌───────────────────────────────────────────────────────────────────┐  │
│  │                     Node Processor Registry                        │  │
│  │  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐          │  │
│  │  │ LLMChat  │  │ AIAssist │  │ AgentLoop│  │ MCPTool  │  ...     │  │
│  │  └──────────┘  └──────────┘  └──────────┘  └──────────┘          │  │
│  └───────────────────────────────────────────────────────────────────┘  │
│                                                                          │
├─────────────────────────────────────────────────────────────────────────┤
│                   Oban (Background Job Processing)                       │
│           WorkflowExecutor | AgentLoopWorker | MCPHealthCheck            │
├─────────────────────────────────────────────────────────────────────────┤
│                   PostgreSQL + Vector Extension (pgvector)               │
└─────────────────────────────────────────────────────────────────────────┘
```

### Component Responsibilities

| Component | Responsibility | Communicates With |
|-----------|----------------|-------------------|
| Tool Registry | Unified tool discovery/execution interface | Agents, NodeProcessors, MCPClientManager |
| MCPClientManager | Manages connections to MCP servers, tool discovery | Tool Registry, MCP Servers (external) |
| AgentLoop (Worker) | Durable ReAct loop execution | LLM, Tool Registry, Memory Layer |
| ConversationServer | Stateful conversation management | AgentLoop, PubSub, LLM |
| Memory Layer | Short/long-term context persistence | AgentLoop, ConversationServer |
| Node Processor Registry | Maps node types to processor modules | WorkflowExecutor, all Processors |

## Component 1: MCP Client Integration

### Architecture Pattern

Use Anubis MCP with a **client-per-server** pattern managed by a central registry.

```
┌─────────────────────────────────────────────────────────────────┐
│                     MCPClientManager (GenServer)                 │
│                                                                  │
│   State: %{                                                      │
│     connections: %{server_id => pid},                           │
│     tools_cache: %{server_id => [tools]},                       │
│     health_status: %{server_id => :healthy | :unhealthy}        │
│   }                                                              │
│                                                                  │
│   Functions:                                                     │
│   - connect_server(config) -> {:ok, server_id}                  │
│   - list_tools(server_id) -> [tools]                            │
│   - call_tool(server_id, tool_name, args) -> result             │
│   - disconnect_server(server_id) -> :ok                         │
└────────────────────────────────┬────────────────────────────────┘
                                 │
         ┌───────────────────────┼───────────────────────┐
         │                       │                       │
         ▼                       ▼                       ▼
┌────────────────┐    ┌────────────────┐    ┌────────────────┐
│ MCPClient #1   │    │ MCPClient #2   │    │ MCPClient #N   │
│ (GenServer)    │    │ (GenServer)    │    │ (GenServer)    │
│                │    │                │    │                │
│ stdio://local  │    │ http://api.com │    │ sse://service  │
└────────────────┘    └────────────────┘    └────────────────┘
```

### Integration with Existing Tool Model

```elixir
# Existing Tool types: "function", "http", "workflow"
# Add new type: "mcp"

# In Agentic.Agents.Tool schema
field :type, :string  # "function" | "http" | "workflow" | "mcp"

# MCP-specific config
field :config, :map
# For MCP tools:
# %{
#   "mcp_server_id" => "uuid-of-server-connection",
#   "tool_name" => "remote_tool_name"
# }
```

### Tool Execution Unification

```elixir
defmodule Agentic.Tools.Executor do
  @moduledoc """
  Unified tool execution interface.
  Routes to appropriate executor based on tool type.
  """

  def execute(%Tool{type: "function"} = tool, args) do
    # Existing: built-in function execution
  end

  def execute(%Tool{type: "http"} = tool, args) do
    # Existing: HTTP request execution
  end

  def execute(%Tool{type: "workflow"} = tool, args) do
    # Existing: Workflow trigger execution
  end

  def execute(%Tool{type: "mcp"} = tool, args) do
    server_id = tool.config["mcp_server_id"]
    tool_name = tool.config["tool_name"]
    MCPClientManager.call_tool(server_id, tool_name, args)
  end
end
```

### MCP Server Configuration Model

```elixir
defmodule Agentic.Integrations.MCPServer do
  use Ecto.Schema

  schema "mcp_servers" do
    field :name, :string
    field :transport, :string  # "stdio" | "http" | "sse"
    field :config, :map  # Transport-specific config
    field :status, :string, default: "disconnected"
    field :discovered_tools, {:array, :map}, default: []

    belongs_to :organization, Agentic.Accounts.Organization
    belongs_to :credential, Agentic.Credentials.Credential

    timestamps()
  end
end
```

### Supervision Tree Addition

```elixir
# In application.ex, add to children:
{Registry, keys: :unique, name: Agentic.MCPRegistry},
{Agentic.Integrations.MCPClientSupervisor, []},
{Agentic.Integrations.MCPClientManager, []}
```

## Component 2: Agentic Execution Loop

### ReAct Pattern State Machine

Extend the existing GenStateMachine pattern in ConversationServer.

```
                    Agentic Loop State Machine

     ┌──────────────────────────────────────────────────────┐
     │                                                       │
     ▼                                                       │
┌─────────┐    user_message    ┌────────────┐               │
│  idle   │ ─────────────────► │  thinking  │               │
└─────────┘                    └─────┬──────┘               │
     ▲                               │                       │
     │                    ┌──────────┴──────────┐           │
     │                    ▼                     ▼           │
     │           ┌──────────────┐      ┌──────────────┐     │
     │           │ tool_calling │      │  responding  │     │
     │           └──────┬───────┘      └──────┬───────┘     │
     │                  │                     │             │
     │                  ▼                     │             │
     │           ┌──────────────┐             │             │
     │           │  observing   │             │             │
     │           └──────┬───────┘             │             │
     │                  │                     │             │
     │                  ▼                     │             │
     │           ┌──────────────┐             │             │
     │           │  deciding    │─────────────┘             │
     │           └──────┬───────┘                           │
     │                  │ (continue/done)                    │
     │                  │                                    │
     │   done           │ continue                           │
     └──────────────────┴────────────────────────────────────┘
```

### Agentic Loop as Node Processor

```elixir
defmodule Agentic.Executions.NodeProcessors.AgentLoop do
  @moduledoc """
  Processor for agentic loop nodes.

  Implements the ReAct pattern: Reason -> Act -> Observe -> Repeat
  Uses Oban Pro workflows for durable execution.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @max_iterations 10

  @impl true
  def execute(node, context) do
    config = node.config
    agent = Agents.get_agent_with_config!(config["agent_id"])

    initial_state = %{
      iteration: 0,
      goal: config["goal"] || context["goal"],
      scratchpad: [],  # ReAct scratchpad for reasoning history
      final_answer: nil
    }

    run_loop(agent, initial_state, context)
  end

  defp run_loop(_agent, %{iteration: n} = state, _context) when n >= @max_iterations do
    {:ok, %{
      status: "max_iterations_reached",
      scratchpad: state.scratchpad,
      final_answer: state.final_answer || "Could not complete task within iteration limit"
    }}
  end

  defp run_loop(agent, state, context) do
    # 1. THINKING: Ask LLM to reason about next step
    thinking_result = think(agent, state, context)

    case thinking_result do
      {:done, answer} ->
        {:ok, %{status: "completed", final_answer: answer, scratchpad: state.scratchpad}}

      {:tool_call, tool_name, args} ->
        # 2. ACTING: Execute the tool
        tool_result = execute_tool(agent, tool_name, args)

        # 3. OBSERVING: Record observation
        observation = %{
          iteration: state.iteration + 1,
          thought: thinking_result.thought,
          action: %{tool: tool_name, args: args},
          observation: tool_result
        }

        new_state = %{state |
          iteration: state.iteration + 1,
          scratchpad: state.scratchpad ++ [observation]
        }

        # 4. DECIDING: Continue loop
        run_loop(agent, new_state, context)

      {:error, reason} ->
        {:error, reason}
    end
  end
end
```

### Integration with Oban Pro for Durability

For long-running agentic tasks, use Oban Pro's workflow features.

```elixir
defmodule Agentic.Workers.AgentLoopWorker do
  use Oban.Pro.Worker,
    queue: :agentic,
    max_attempts: 3

  alias Oban.Pro.Workflow

  @impl true
  def process(%Job{args: %{"agent_id" => agent_id, "goal" => goal}} = job) do
    # Create checkpoints for each iteration
    # Use grafting for dynamic tool execution

    Workflow.new()
    |> Workflow.put_context(%{agent_id: agent_id, goal: goal})
    |> Workflow.add_cascade(:think, &think_step/1)
    |> Workflow.add_graft(:act, &dynamic_tool_step/1, deps: :think)
    |> Workflow.add_cascade(:observe, &observe_step/1, deps: :act)
    |> Workflow.add_cascade(:decide, &decide_step/1, deps: :observe)
    |> Oban.insert_all()
  end
end
```

### Memory Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                       Memory Layer                               │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  Short-Term Memory (In-Process)                                 │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │ ConversationServer.state                                    │ │
│  │ - Current conversation messages                             │ │
│  │ - Active tool results                                       │ │
│  │ - Scratchpad (current task reasoning)                       │ │
│  └────────────────────────────────────────────────────────────┘ │
│                              │                                   │
│                              ▼ (persist on checkpoints)          │
│  Long-Term Memory (PostgreSQL)                                  │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │ Conversation + Message tables                               │ │
│  │ - Full conversation history                                 │ │
│  │ - Tool call/result logs                                     │ │
│  └────────────────────────────────────────────────────────────┘ │
│                              │                                   │
│                              ▼ (semantic retrieval)              │
│  Vector Memory (pgvector)                                       │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │ Knowledge embeddings                                        │ │
│  │ - Historical conversation summaries                         │ │
│  │ - Domain knowledge chunks                                   │ │
│  │ - User preference embeddings                                │ │
│  └────────────────────────────────────────────────────────────┘ │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

## Component 3: Extensible Node System

### Enhanced Behaviour with Capabilities

```elixir
defmodule Agentic.Executions.NodeProcessors.Behaviour do
  @moduledoc """
  Enhanced behaviour for node processors with capability declarations.
  """

  alias Agentic.Workflows.Node

  @callback execute(node :: Node.t(), context :: map()) ::
              {:ok, map()} | {:error, term()} | :skip

  @callback capabilities() :: keyword()
  # Returns:
  # [
  #   async: true/false,           # Can run asynchronously
  #   streaming: true/false,       # Supports streaming output
  #   human_in_loop: true/false,   # May require human intervention
  #   side_effects: true/false,    # Has external side effects
  #   agentic: true/false          # Implements agentic loop
  # ]

  @callback input_schema() :: map() | nil
  # JSON Schema for expected inputs

  @callback output_schema() :: map() | nil
  # JSON Schema for outputs

  @optional_callbacks [capabilities: 0, input_schema: 0, output_schema: 0]
end
```

### Node Processor Registry

```elixir
defmodule Agentic.Executions.NodeProcessorRegistry do
  @moduledoc """
  Registry for node processors.
  Enables dynamic registration and discovery.
  """

  use GenServer

  def start_link(opts) do
    GenServer.start_link(__MODULE__, :ok, name: __MODULE__)
  end

  def register(type, module) when is_binary(type) and is_atom(module) do
    GenServer.call(__MODULE__, {:register, type, module})
  end

  def get_processor(type) do
    GenServer.call(__MODULE__, {:get, type})
  end

  def list_processors do
    GenServer.call(__MODULE__, :list)
  end

  @impl true
  def init(:ok) do
    # Register built-in processors
    processors = %{
      "trigger_webhook" => Agentic.Executions.NodeProcessors.TriggerWebhook,
      "trigger_email" => Agentic.Executions.NodeProcessors.TriggerEmail,
      "trigger_whatsapp" => Agentic.Executions.NodeProcessors.TriggerWhatsApp,
      "trigger_schedule" => Agentic.Executions.NodeProcessors.TriggerSchedule,
      "llm_chat" => Agentic.Executions.NodeProcessors.LLMChat,
      "ai_assistant" => Agentic.Executions.NodeProcessors.AIAssistant,
      "ai_prompt" => Agentic.Executions.NodeProcessors.AIPrompt,
      "transform_data" => Agentic.Executions.NodeProcessors.TransformData,
      "condition" => Agentic.Executions.NodeProcessors.Condition,
      "http_request" => Agentic.Executions.NodeProcessors.HTTPRequest,
      "send_whatsapp" => Agentic.Executions.NodeProcessors.SendWhatsApp,
      # New agentic processors
      "agent_loop" => Agentic.Executions.NodeProcessors.AgentLoop,
      "mcp_tool" => Agentic.Executions.NodeProcessors.MCPTool,
      "human_approval" => Agentic.Executions.NodeProcessors.HumanApproval
    }

    {:ok, %{processors: processors}}
  end

  @impl true
  def handle_call({:register, type, module}, _from, state) do
    # Validate module implements behaviour
    if function_exported?(module, :execute, 2) do
      {:reply, :ok, put_in(state.processors[type], module)}
    else
      {:reply, {:error, :invalid_processor}, state}
    end
  end

  @impl true
  def handle_call({:get, type}, _from, state) do
    processor = Map.get(state.processors, type, Agentic.Executions.NodeProcessors.Default)
    {:reply, processor, state}
  end

  @impl true
  def handle_call(:list, _from, state) do
    {:reply, state.processors, state}
  end
end
```

### Updated WorkflowExecutor Integration

```elixir
# In WorkflowExecutor, replace hardcoded get_processor:

defp execute_node(node, context) do
  processor = NodeProcessorRegistry.get_processor(node.type)

  # Check capabilities for special handling
  capabilities = get_capabilities(processor)

  if capabilities[:async] do
    execute_async(processor, node, context)
  else
    processor.execute(node, context)
  end
end

defp get_capabilities(processor) do
  if function_exported?(processor, :capabilities, 0) do
    processor.capabilities()
  else
    []  # Default: no special capabilities
  end
end
```

## Component 4: Context and State Management at Scale

### Layered Context Architecture

```elixir
defmodule Agentic.Context do
  @moduledoc """
  Layered context management for workflow and agentic execution.
  """

  defstruct [
    :execution_id,
    :workflow_context,      # Static workflow-level data
    :node_outputs,          # Map of node_id => output (current approach)
    :conversation_history,  # For agentic nodes
    :scratchpad,            # ReAct reasoning history
    :memory_refs            # References to long-term memory
  ]

  def new(execution) do
    %__MODULE__{
      execution_id: execution.id,
      workflow_context: execution.trigger_data || %{},
      node_outputs: %{},
      conversation_history: [],
      scratchpad: [],
      memory_refs: []
    }
  end

  def put_node_output(context, node_id, output) do
    %{context | node_outputs: Map.put(context.node_outputs, node_id, output)}
  end

  def add_to_scratchpad(context, entry) do
    %{context | scratchpad: context.scratchpad ++ [entry]}
  end

  def to_map(context) do
    # Flatten for node processor consumption
    Map.merge(context.workflow_context, context.node_outputs)
  end
end
```

### Scaling Considerations

| Scale | Context Strategy | Memory Strategy |
|-------|------------------|-----------------|
| 0-1k users | In-memory GenServer state | PostgreSQL only |
| 1k-100k users | GenServer + ETS caching | PostgreSQL + pgvector |
| 100k+ users | Distributed state (Horde) | PostgreSQL + Redis + pgvector |

### Context Window Management

```elixir
defmodule Agentic.Context.WindowManager do
  @moduledoc """
  Manages LLM context window constraints.
  Implements summarization and truncation strategies.
  """

  @default_max_tokens 128_000  # Claude 3.5 context

  def fit_to_window(messages, max_tokens \\ @default_max_tokens) do
    current_tokens = estimate_tokens(messages)

    if current_tokens <= max_tokens do
      messages
    else
      # Strategy: Keep system prompt + summarize middle + keep recent
      {system, rest} = split_system_message(messages)
      {recent, older} = split_at_token_limit(rest, max_tokens * 0.3)

      summary = summarize_messages(older)

      system ++ [summary_message(summary)] ++ recent
    end
  end

  defp summarize_messages(messages) do
    # Use LLM to create summary of older messages
    # This is a placeholder - actual implementation would call LLM
    "Summary of previous conversation..."
  end
end
```

## Data Flow

### Workflow with Agentic Node

```
┌──────────────┐
│ Trigger Node │
│  (Webhook)   │
└──────┬───────┘
       │ context: %{trigger_data: payload}
       ▼
┌──────────────┐
│  Transform   │
│    Node      │
└──────┬───────┘
       │ context: %{trigger_data: ..., transform_1: output}
       ▼
┌──────────────────────────────────────────────────────────┐
│                    Agent Loop Node                        │
│  ┌────────────────────────────────────────────────────┐  │
│  │  Iteration 1:                                       │  │
│  │  Thought: "I need to research this topic"          │  │
│  │  Action: call_tool("web_search", {query: "..."})   │  │
│  │  Observation: [search results]                      │  │
│  ├────────────────────────────────────────────────────┤  │
│  │  Iteration 2:                                       │  │
│  │  Thought: "Now I should summarize findings"        │  │
│  │  Action: call_tool("mcp_summarize", {text: ...})   │  │
│  │  Observation: [summary]                             │  │
│  ├────────────────────────────────────────────────────┤  │
│  │  Iteration 3:                                       │  │
│  │  Thought: "I have enough to answer"                │  │
│  │  Action: respond(final_answer)                      │  │
│  └────────────────────────────────────────────────────┘  │
└──────────────────────────┬───────────────────────────────┘
       │ context: %{..., agent_loop_1: {scratchpad, final_answer}}
       ▼
┌──────────────┐
│   Response   │
│     Node     │
└──────────────┘
```

### MCP Tool Discovery and Execution Flow

```
┌─────────────┐     1. Initialize        ┌─────────────────┐
│  MCPClient  │ ◄───────────────────────►│   MCP Server    │
│  Manager    │                          │   (External)    │
└──────┬──────┘                          └────────┬────────┘
       │                                          │
       │ 2. tools/list                            │
       ├─────────────────────────────────────────►│
       │                                          │
       │ 3. [tool definitions]                    │
       │◄─────────────────────────────────────────┤
       │                                          │
       │ 4. Cache tools in registry               │
       │                                          │
  ┌────┴────┐                                     │
  │  Tool   │                                     │
  │Registry │                                     │
  └────┬────┘                                     │
       │                                          │
       │ 5. Agent requests tool execution         │
       │                                          │
       │ 6. tools/call                            │
       ├─────────────────────────────────────────►│
       │                                          │
       │ 7. {result: ...}                         │
       │◄─────────────────────────────────────────┤
       │                                          │
       ▼                                          │
  Return to                                       │
  Agent Loop                                      │
```

## Architectural Patterns

### Pattern 1: Behaviour + Registry for Extensibility

**What:** Use Elixir behaviours to define contracts, registry GenServer for dynamic dispatch
**When to use:** Node processors, tool executors, LLM adapters
**Trade-offs:**
- Pro: Compile-time safety, easy testing, hot-code upgrades
- Con: Slight indirection, requires GenServer for dynamic registration

**Example:**
```elixir
# Define behaviour
defmodule MyBehaviour do
  @callback execute(term()) :: {:ok, term()} | {:error, term()}
end

# Implement
defmodule MyImpl do
  @behaviour MyBehaviour
  def execute(input), do: {:ok, process(input)}
end

# Register dynamically
NodeProcessorRegistry.register("my_type", MyImpl)
```

### Pattern 2: GenStateMachine for Agentic Loops

**What:** Use gen_statem for explicit state transitions in conversation/agent loops
**When to use:** ConversationServer, AgentLoop state management
**Trade-offs:**
- Pro: Explicit states, timeout handling, state enter callbacks
- Con: More complex than GenServer for simple cases

### Pattern 3: Oban Pro Workflows for Durability

**What:** Use Oban Pro's workflow primitives for multi-step agentic execution
**When to use:** Long-running agent tasks, human-in-the-loop workflows
**Trade-offs:**
- Pro: Durable, checkpointed, supports grafting for dynamic expansion
- Con: Requires Oban Pro license, adds complexity

### Pattern 4: Layered Memory with Context Windows

**What:** Short-term (GenServer) + Long-term (PostgreSQL) + Semantic (pgvector)
**When to use:** Agentic execution requiring memory across sessions
**Trade-offs:**
- Pro: Scalable, queryable, supports semantic retrieval
- Con: Complexity of managing multiple storage layers

## Anti-Patterns to Avoid

### Anti-Pattern 1: Unbounded Agent Loops

**What people do:** Let agents run indefinitely without termination conditions
**Why it's wrong:** Resource exhaustion, infinite loops, unpredictable costs
**Do this instead:**
- Set explicit max_iterations (10-50 typically)
- Implement timeout guards
- Use circuit breakers for tool calls
- Track token usage per execution

### Anti-Pattern 2: Passing Full Context to Every Node

**What people do:** Clone entire context map to every node
**Why it's wrong:** Memory bloat, context window overflow, slow execution
**Do this instead:**
- Only pass relevant upstream outputs
- Use references to large data stored elsewhere
- Implement context compression for LLM calls

### Anti-Pattern 3: Synchronous MCP Calls in Hot Path

**What people do:** Block on MCP server responses during workflow execution
**Why it's wrong:** Timeout risk, cascading failures, poor UX
**Do this instead:**
- Use async execution with timeouts
- Implement circuit breaker pattern
- Cache tool discovery results
- Use health checks to proactively detect failures

### Anti-Pattern 4: Monolithic Agent Definition

**What people do:** Single large agent with all tools and capabilities
**Why it's wrong:** Complex prompts, tool confusion, poor specialization
**Do this instead:**
- Create specialized agents for specific domains
- Use orchestrator pattern to route to specialists
- Limit tools per agent to relevant subset

## Build Order Implications

Based on component dependencies, recommended implementation order:

### Phase 1: Foundation (Weeks 1-2)
1. **Node Processor Registry** - Replace hardcoded `get_processor/1` with registry
2. **Enhanced Behaviour** - Add capabilities, input/output schemas
3. **Context Struct** - Formalize context passing

*Rationale:* These are non-breaking enhancements to existing code that enable future phases.

### Phase 2: MCP Integration (Weeks 3-4)
1. **MCPServer model** - Database schema for server configs
2. **MCPClientManager** - GenServer for connection management
3. **Anubis MCP integration** - Client wrapper using library
4. **Tool type: "mcp"** - New tool type in executor

*Rationale:* MCP integration is self-contained and provides immediate value by connecting to external tool servers.

### Phase 3: Agentic Loop (Weeks 5-7)
1. **AgentLoop processor** - ReAct pattern implementation
2. **Memory layer** - Short-term + long-term persistence
3. **Context window management** - Summarization strategies
4. **Oban Pro integration** - Durable workflow execution (if using Pro)

*Rationale:* Requires MCP integration for external tools. Most complex component with highest risk.

### Phase 4: Polish & Scale (Weeks 8+)
1. **Human-in-the-loop** - Approval nodes, workflow pausing
2. **pgvector integration** - Semantic memory retrieval
3. **Observability** - Telemetry, distributed tracing
4. **Performance optimization** - Caching, connection pooling

*Rationale:* Refinements after core functionality is proven.

## Integration with Existing Architecture

### Minimal Changes to Existing Code

| File | Change Required | Scope |
|------|-----------------|-------|
| `WorkflowExecutor` | Replace `get_processor/1` with registry call | Small |
| `NodeProcessors.Behaviour` | Add optional callbacks | Backward compatible |
| `Agents.Tool` | Add "mcp" type to schema | Small |
| `ConversationServer` | Extend states for agentic loop | Medium |
| `application.ex` | Add MCP supervision tree | Small |

### New Modules

| Module | Purpose |
|--------|---------|
| `Agentic.Integrations.MCPClientManager` | MCP connection management |
| `Agentic.Integrations.MCPServer` | Schema for MCP server configs |
| `Agentic.Executions.NodeProcessorRegistry` | Dynamic processor dispatch |
| `Agentic.Executions.NodeProcessors.AgentLoop` | ReAct pattern processor |
| `Agentic.Executions.NodeProcessors.MCPTool` | MCP tool invocation processor |
| `Agentic.Context` | Formalized context struct |
| `Agentic.Context.WindowManager` | LLM context management |
| `Agentic.Memory` | Memory layer abstraction |

## Sources

### MCP Protocol
- [MCP Architecture Overview](https://modelcontextprotocol.io/docs/learn/architecture) - HIGH confidence
- [Anubis MCP GitHub](https://github.com/zoedsoupe/anubis-mcp) - HIGH confidence
- [Hermes MCP RFC](https://hexdocs.pm/hermes_mcp/rfc.html) - HIGH confidence

### Agentic Patterns
- [Letta Agent Loop Architecture](https://www.letta.com/blog/letta-v1-agent) - HIGH confidence
- [Google Cloud Agentic Design Patterns](https://docs.cloud.google.com/architecture/choose-design-pattern-agentic-ai-system) - HIGH confidence
- [Oban Pro Agentic Workflows](https://oban.pro/articles/unlocking-agentic-workflows-with-oban-pro) - HIGH confidence
- [AI Agent Orchestration (Redis)](https://redis.io/blog/ai-agent-orchestration/) - MEDIUM confidence
- [Vellum Agentic Workflows Guide](https://www.vellum.ai/blog/agentic-workflows-emerging-architectures-and-design-patterns) - MEDIUM confidence

### Elixir Patterns
- [Extensibility with Behaviours](https://www.djm.org.uk/posts/writing-extensible-elixir-with-behaviours-adapters-pluggable-backends/) - HIGH confidence
- [Application Layering Pattern](https://aaronrenner.io/2019/09/18/application-layering-a-pattern-for-extensible-elixir-application-design.html) - MEDIUM confidence
- [Elixir School Behaviours](https://elixirschool.com/en/lessons/advanced/behaviours) - HIGH confidence

### Workflow Engines
- [n8n Architecture Deep Dive](https://jimmysong.io/blog/n8n-deep-dive/) - MEDIUM confidence
- [NocoBase Workflow Engine](https://deepwiki.com/nocobase/nocobase/3.2-workflow-engine) - MEDIUM confidence

---

*Architecture research for: Agentic Workflow Platform Enhancement*
*Researched: 2026-01-22*
