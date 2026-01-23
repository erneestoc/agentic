# Codebase Structure

**Analysis Date:** 2026-01-22

## Directory Layout

```
/Users/ernesto/workspace/agentic/
├── lib/                           # Elixir source code
│   ├── agentic/                   # Core business logic (contexts)
│   │   ├── accounts/              # User/org management
│   │   ├── agents/                # AI agent definitions
│   │   ├── conversations/         # Chat history & messaging
│   │   ├── credentials/           # Encrypted credential storage
│   │   ├── executions/            # Workflow execution state & node processors
│   │   │   └── node_processors/   # Pluggable node handlers
│   │   ├── integrations/          # External service adapters (WhatsApp, Email)
│   │   ├── llm/                   # LLM provider adapters (Anthropic, OpenAI)
│   │   ├── workers/               # Oban background job workers
│   │   └── workflows/             # Workflow graph models (nodes, edges, triggers)
│   │
│   └── agentic_web/               # Web interface (Phoenix)
│       ├── controllers/           # HTTP request handlers
│       ├── live/                  # LiveView real-time views
│       │   ├── agent_live/
│       │   ├── conversation_live/
│       │   ├── workflow_live/
│       │   ├── execution_live/
│       │   ├── integration_live/
│       │   ├── dashboard_live/
│       │   └── resources_live/
│       ├── components/            # Reusable UI components & layouts
│       ├── router.ex              # Route definitions
│       ├── user_auth.ex           # Authentication plugs
│       └── gettext.ex             # Internationalization
│
├── config/                        # Environment configuration
│   ├── config.exs                 # Base config
│   ├── dev.exs                    # Development overrides
│   ├── prod.exs                   # Production overrides
│   ├── test.exs                   # Test overrides
│   └── runtime.exs                # Runtime config (env vars)
│
├── priv/                          # Private application data
│   ├── repo/
│   │   ├── migrations/            # Ecto database migrations
│   │   └── seeds.exs              # Database seeding
│   ├── static/                    # Static assets (built by esbuild/tailwind)
│   │   ├── assets/js/
│   │   ├── assets/css/
│   │   ├── images/
│   │   └── favicon.ico
│   └── gettext/                   # Translation files
│
├── test/                          # Test suite
│   ├── agentic/                   # Context tests
│   ├── agentic_web/               # Web tests
│   ├── support/                   # Test helpers & fixtures
│   └── test_helper.exs
│
├── assets/                        # Frontend source (TypeScript, CSS)
│   ├── js/                        # JavaScript/TypeScript
│   ├── css/                       # Tailwind CSS
│   └── tsconfig.json
│
├── .planning/                     # GSD planning output
│   └── codebase/                  # Generated codebase analysis docs
│
├── mix.exs                        # Mix project definition & dependencies
├── mix.lock                       # Dependency lock file
├── .formatter.exs                 # Code formatter configuration
├── .gitignore
├── README.md
└── AGENTS.md                      # Agent system documentation
```

## Directory Purposes

**lib/agentic/ (Business Logic):**
- Purpose: Domain models, contexts (CRUD), business logic
- Contains: Ecto schemas, query builders, domain operations
- Key files: `accounts.ex`, `agents.ex`, `workflows.ex`, `executions.ex`, `conversations.ex`, `integrations.ex`

**lib/agentic/accounts/ (User/Org Management):**
- Purpose: User registration, authentication, organization multi-tenancy
- Key files:
  - `user.ex`: User model with password hashing
  - `organization.ex`: Tenant root aggregate
  - `organization_membership.ex`: User→Org assignment
  - `user_token.ex`: Session/email tokens
  - `user_notifier.ex`: Email notifications

**lib/agentic/agents/ (AI Agents):**
- Purpose: AI agent configuration, prompts, and tools
- Key files:
  - `agent.ex`: Agent model with LLM settings
  - `prompt.ex`: Versioned prompts with activation
  - `tool.ex`: Agent tools (function definitions for LLM)

**lib/agentic/workflows/ (Workflow Definition):**
- Purpose: Workflow graph structure
- Key files:
  - `workflow.ex`: Workflow container (metadata, status, version)
  - `node.ex`: Processing steps (type-based)
  - `edge.ex`: Directed connections (source→target)
  - `trigger.ex`: Entry points (webhook, schedule, email)
  - `node_types.ex`: Type constants

**lib/agentic/executions/ (Workflow Execution):**
- Purpose: Execution state and node processing
- Key files:
  - `workflow_execution.ex`: Execution instance (pending→running→completed/failed)
  - `node_execution.ex`: Per-node state (input/output tracking)
  - `node_processors/behaviour.ex`: Processor interface
  - `node_processors/*.ex`: Handlers (LLMChat, HTTPRequest, Condition, etc.)

**lib/agentic/conversations/ (Chat):**
- Purpose: Multi-turn conversations between users and agents
- Key files:
  - `conversation.ex`: Conversation container
  - `message.ex`: Individual messages
  - `conversation_server.ex`: GenServer for real-time chat (referenced, not fully shown)

**lib/agentic/integrations/ (External Services):**
- Purpose: Third-party service adapters
- Key files:
  - `integration.ex`: Integration instance model
  - `email_inbox.ex`: Email channel configuration
  - `whatsapp/adapter.ex`: WhatsApp messaging

**lib/agentic/llm/ (LLM Providers):**
- Purpose: Pluggable LLM provider adapters
- Key files:
  - `llm.ex`: Router to select correct provider
  - `behaviour.ex`: Provider interface
  - `anthropic.ex`: Anthropic API adapter
  - `openai_compatible.ex`: OpenAI-compatible API adapter

**lib/agentic/workers/ (Background Jobs):**
- Purpose: Asynchronous processing
- Key files:
  - `workflow_executor.ex`: Oban worker that executes workflows (graph traversal)

**lib/agentic/credentials/ (Secrets):**
- Purpose: Encrypted credential storage
- Key files:
  - `credential.ex`: Encrypted config container (cloak_ecto)

**lib/agentic_web/ (Web Layer):**
- Purpose: Phoenix web interface
- Controllers: `user_registration_controller`, `user_session_controller`, `page_controller`, `webhook_controller`
- LiveViews: Real-time views for agents, workflows, conversations, executions, integrations
- Components: Reusable UI elements and page layouts

**config/ (Configuration):**
- `config.exs`: Base configuration (endpoints, repos, compilers)
- `dev.exs`: Development environment (hot reload, live dashboard)
- `test.exs`: Test environment (sandbox adapter)
- `prod.exs`: Production hardening
- `runtime.exs`: Runtime environment variables (used in Docker/production)

**priv/repo/migrations/ (Database):**
- Location: `/Users/ernesto/workspace/agentic/priv/repo/migrations/`
- Migrations: Versioned schema changes using Ecto
- Key tables: users, organizations, workflows, nodes, edges, executions, agents, conversations, messages, credentials, integrations

**test/ (Tests):**
- Location: `/Users/ernesto/workspace/agentic/test/`
- Structure mirrors `lib/` structure
- Support: Fixtures, helper modules in `test/support/`

## Key File Locations

**Entry Points:**
- `lib/agentic/application.ex`: OTP application startup, supervisor tree
- `lib/agentic_web/router.ex`: Route definitions and pipelines
- `lib/agentic_web/endpoint.ex`: Phoenix endpoint configuration (not shown, auto-generated)

**Configuration:**
- `config/config.exs`: Central configuration
- `config/runtime.exs`: Runtime env var loading
- `mix.exs`: Project manifest and dependencies

**Core Logic:**
- `lib/agentic/agents.ex`: Agent CRUD and operations
- `lib/agentic/workflows.ex`: Workflow graph operations
- `lib/agentic/executions.ex`: Execution state management
- `lib/agentic/conversations.ex`: Conversation management
- `lib/agentic/integrations.ex`: Integration management
- `lib/agentic/accounts.ex`: User/org operations

**Workflow Execution:**
- `lib/agentic/workers/workflow_executor.ex`: Graph traversal and node execution orchestration
- `lib/agentic/executions/node_processors/`: Individual node type handlers

**LLM Integration:**
- `lib/agentic/llm.ex`: Provider routing
- `lib/agentic/llm/anthropic.ex`: Anthropic adapter
- `lib/agentic/llm/openai_compatible.ex`: OpenAI-compatible adapter

**Testing:**
- `test/test_helper.exs`: Test configuration
- `test/support/`: Fixtures, data builders, helper functions

## Naming Conventions

**Files:**
- `*.ex`: Elixir source files
- `*.exs`: Elixir scripts (migrations, config, test)
- `context_name.ex`: Context module file (e.g., `agents.ex` for `Agentic.Agents` context)
- `submodule/file_name.ex`: Nested module (e.g., `accounts/user.ex` for `Agentic.Accounts.User`)

**Directories:**
- `snake_case`: All directories use snake_case (e.g., `agent_live`, `node_processors`)
- Context grouping: Grouped by domain (agents, workflows, executions, etc.)

**Modules:**
- `PascalCase`: All module names use PascalCase
- Hierarchy: `Agentic.Domain.Subdomain` (e.g., `Agentic.Workflows.Node`)

**Functions:**
- `snake_case`: All function names use snake_case
- Pattern: `list_*`, `get_*`, `get_*!`, `create_*`, `update_*`, `delete_*`, `change_*` (Ecto convention)

## Where to Add New Code

**New Feature (Domain Logic):**
- Primary code: `lib/agentic/new_feature/` directory
  - Create context: `lib/agentic/new_feature.ex` (public API)
  - Models: `lib/agentic/new_feature/model_name.ex` (Ecto schemas)
  - Tests: `test/agentic/new_feature_test.exs`
- Web views: `lib/agentic_web/live/new_feature_live/`

**New Component/Module:**
- Core logic: `lib/agentic/existing_context/module_name.ex`
- Tests: `test/agentic/existing_context/module_name_test.exs`
- If UI-heavy: `lib/agentic_web/live/feature_live/component_name.ex`

**Utilities/Helpers:**
- Shared helpers: `lib/agentic/common/` or domain-specific directory
- Web helpers: `lib/agentic_web/components/` or `lib/agentic_web/live/helpers.ex`

**Node Processor (Workflow Node Type):**
- Location: `lib/agentic/executions/node_processors/node_type_name.ex`
- Must implement: `Agentic.Executions.NodeProcessors.Behaviour`
- Add to dispatcher: Update `lib/agentic/executions/node_processors/default.ex` to route to new processor

**Integration with External Service:**
- Location: `lib/agentic/integrations/service_name/` or `lib/agentic/llm/provider_name.ex`
- Credential storage: Use `Agentic.Credentials` context
- Configuration: Store in `Integration.config` (encrypted via cloak_ecto)

## Special Directories

**assets/ (Frontend Source):**
- Purpose: TypeScript, JavaScript, CSS source files
- Generated by: esbuild and tailwind CLI
- Output: `priv/static/assets/` (served as static files)
- Committed: Yes (source)

**priv/static/ (Built Assets):**
- Purpose: Compiled JavaScript, CSS, and images
- Generated by: esbuild, tailwind, phx.digest
- Committed: No (.gitignore)
- Build command: `mix assets.build` (dev) or `mix assets.deploy` (prod)

**deps/ (Dependencies):**
- Purpose: Downloaded Elixir packages (from Hex) and Git repos
- Generated by: `mix deps.get`
- Committed: No (.gitignore)
- Include Phoenix Live View, Ecto, Oban, etc.

**.planning/ (GSD Generated Docs):**
- Purpose: Codebase analysis and planning documents
- Auto-generated: By `/gsd` commands
- Committed: Yes (for team reference)

**_build/ (Compiled Output):**
- Purpose: Compiled BEAM bytecode and artifacts
- Generated by: `mix compile`
- Committed: No (.gitignore)

---

*Structure analysis: 2026-01-22*
