# Architecture

**Analysis Date:** 2026-01-22

## Pattern Overview

**Overall:** Domain-Driven Design with Bounded Contexts (Phoenix web framework)

**Key Characteristics:**
- Multi-layered architecture: Contexts (business logic) → Web layer (LiveView/controllers)
- Event-driven workflow execution using Oban background jobs
- Repository pattern for data persistence using Ecto
- Pluggable node processor pattern for extensible workflow nodes
- PubSub-based real-time updates for workflow executions

## Layers

**Business Logic (Contexts):**
- Purpose: Encapsulate domain models and business operations
- Location: `lib/agentic/*.ex` (e.g., `lib/agentic/agents.ex`, `lib/agentic/workflows.ex`)
- Contains: Query builders, changesets, business operations (CRUD + domain-specific actions)
- Depends on: Repo (data access), external services via integrations
- Used by: Web controllers, LiveViews, workers, other contexts

**Web Layer:**
- Purpose: HTTP/HTML interface and real-time views
- Location: `lib/agentic_web/` (controllers, LiveViews, components)
- Contains: Route handlers, LiveView state management, UI components, forms
- Depends on: Business contexts, session management
- Used by: End users via browser

**Background Workers:**
- Purpose: Asynchronous job processing (workflow execution, polling, etc.)
- Location: `lib/agentic/workers/` (Oban workers)
- Contains: `WorkflowExecutor` job handler
- Depends on: Executions, Workflows contexts
- Triggered by: Oban job queue

**Node Processing:**
- Purpose: Extensible node execution handlers for workflow graph execution
- Location: `lib/agentic/executions/node_processors/`
- Contains: Pluggable processor modules implementing `NodeProcessors.Behaviour`
- Examples: `LLMChat`, `HTTPRequest`, `Condition`, `AIAssistant`, `SendWhatsApp`, `TriggerWebhook`, `TriggerSchedule`

**Integrations:**
- Purpose: External service adapters (WhatsApp, Email, LLM providers)
- Location: `lib/agentic/integrations/`, `lib/agentic/llm/`
- Contains: Provider-specific adapters, credential management
- Examples: `Agentic.LLM.Anthropic`, `Agentic.LLM.OpenAICompatible`, `WhatsApp.Adapter`

## Data Flow

**Workflow Execution Flow:**

1. **Trigger Phase:** Webhook/scheduled trigger creates `WorkflowExecution` record
2. **Queue Phase:** `Agentic.Workers.WorkflowExecutor` Oban job added to queue
3. **Graph Traversal:** Worker loads workflow with nodes/edges, finds start nodes
4. **Node Execution:** For each node:
   - Create `NodeExecution` record
   - Route to appropriate processor (LLMChat, HTTPRequest, Condition, etc.)
   - Processor executes and returns output
   - Update `NodeExecution` with result
   - Merge output into execution context
5. **Successor Execution:** Build adjacency map, execute next nodes using context
6. **Completion:** Mark execution completed/failed, broadcast via PubSub

**State Management:**
- `Agentic.Executions.WorkflowExecution`: Top-level execution state (pending→running→completed/failed/cancelled)
- `Agentic.Executions.NodeExecution`: Per-node state with input/output
- `context`: Map passed through execution chain, keyed by node ID with outputs
- PubSub broadcasts: `Agentic.Executions.subscribe(execution_id)` → `{:execution_updated, execution}`

**Conversation Flow:**
- Multi-turn conversations between users and AI agents
- Stored in `Conversation` and `Message` models
- `ConversationServer`: GenServer for state management (future enhancement referenced in models)
- Channel support: WhatsApp, Email, HTTP

## Key Abstractions

**Context Pattern:**
- Purpose: Group related domain operations and data models
- Examples: `Agentic.Agents`, `Agentic.Workflows`, `Agentic.Executions`, `Agentic.Conversations`
- Pattern: Functions like `list_*`, `get_*!`, `create_*`, `update_*`, `delete_*`, domain-specific ops

**Node Processor Behaviour:**
- Purpose: Pluggable execution handlers for different node types
- Location: `lib/agentic/executions/node_processors/behaviour.ex`
- Interface: `execute(node :: Node.t(), context :: map()) :: {:ok, map()} | {:error, term()} | :skip`
- Routing: `lib/agentic/executions/node_processors/default.ex` dispatches based on `node.type`

**Credential Management:**
- Purpose: Encrypted storage of API keys and service credentials
- Pattern: `Agentic.Credentials` context with `cloak_ecto` encryption
- Usage: LLM providers, integrations load credentials at runtime

**Workflow Graph Model:**
- Purpose: DAG (directed acyclic graph) representation of workflow
- Components:
  - `Agentic.Workflows.Workflow`: Container with metadata
  - `Agentic.Workflows.Node`: Processing steps
  - `Agentic.Workflows.Edge`: Source→Target connections
  - `Agentic.Workflows.Trigger`: Entry points (webhook, schedule, email)

## Entry Points

**HTTP Routes:**
- Location: `lib/agentic_web/router.ex`
- Public endpoints:
  - `GET /` → PageController
  - `POST/GET /api/webhooks/:token` → WebhookController (integration webhooks)
  - `POST /api/webhooks/trigger/:token` → WebhookController (workflow triggers)
- Authenticated LiveView routes (protected by `AgenticWeb.UserAuth`):
  - `/workflows`, `/agents`, `/conversations`, `/integrations`, `/executions`, `/resources`

**Application Start:**
- Location: `lib/agentic/application.ex`
- Supervisor tree:
  - `Agentic.Repo`: Database connection
  - `Agentic.PubSub`: Phoenix PubSub server
  - `Oban`: Background job processor
  - `Agentic.ConversationRegistry`: Conversation server registry
  - `Agentic.ConversationSupervisor`: DynamicSupervisor for conversation GenServers
  - `AgenticWeb.Endpoint`: Phoenix HTTP server

**Workflow Triggers:**
- Manual: `Agentic.Workflows.create_trigger`, then call workflow executor
- Webhook: `WebhookController.trigger_workflow` → `Agentic.Executions.create_execution_from_trigger`
- Scheduled: Oban cron jobs (referenced but not fully shown)

## Error Handling

**Strategy:** Result tuples with error detail preservation

**Patterns:**
- Context functions return `{:ok, result}` or `{:error, reason}`
- Changesets capture validation errors
- Node processors return `{:ok, output}`, `{:error, reason}`, or `:skip`
- Worker catches exceptions, logs, updates execution with error message
- PubSub broadcasts failures in real-time for UI updates

## Cross-Cutting Concerns

**Logging:**
- `Logger` module used throughout
- WorkflowExecutor logs warnings/errors during execution
- Structured logging via telemetry (Phoenix telemetry infrastructure)

**Validation:**
- Ecto changesets validate all model changes
- Schema-level validations in model modules
- `validate_required`, `validate_inclusion` patterns

**Authentication:**
- `AgenticWeb.UserAuth` plug handles session/token validation
- `ensure_authenticated` and `require_authenticated_user` plugs on routes
- LiveView hooks enforce authentication via `on_mount` callback

**Multi-tenancy:**
- All models scoped to `organization_id`
- `Agentic.Accounts.Organization` as tenant boundary
- `Agentic.Accounts.OrganizationMembership` for user assignments

---

*Architecture analysis: 2026-01-22*
