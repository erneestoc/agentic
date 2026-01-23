# Agentic

## What This Is

An agentic workflow automation platform (SaaS) where technical-adjacent non-developers — business analysts, product managers, entrepreneurs, developers — can visually build AI-powered workflows. Users create automations that handle conversational interfaces, process documents, connect to external APIs and tools, and make autonomous decisions, all without writing code.

## Core Value

Non-developers can build flexible, intelligent automation workflows through a visual interface that "just works" — reliable execution, intuitive configuration, and genuine agentic capabilities.

## Requirements

### Validated

<!-- Shipped and confirmed valuable. -->

- ✓ Workflow DAG engine with node-based execution — existing
- ✓ Visual workflow builder with drag-and-drop — existing
- ✓ Multi-LLM support (Anthropic, OpenAI-compatible) — existing
- ✓ Conversation system with multi-turn memory — existing
- ✓ Trigger types: webhook, schedule, email — existing
- ✓ Node processors: LLM chat, HTTP request, conditions, WhatsApp, AI assistant — existing
- ✓ Credential management with encryption — existing
- ✓ Multi-tenant architecture with organizations — existing
- ✓ Context passing between workflow nodes — existing

### Active

<!-- Current scope. Building toward these. -->

**Node Completeness**
- [ ] Implement missing node processors (ai_classify, ai_extract, extract_text, code, parse_json, merge, loop, switch)
- [ ] Fix AIPrompt node to use credential system instead of hardcoded config
- [ ] Implement edge condition evaluation for conditional routing

**Node UX**
- [ ] Node-by-node UX pass: dropdowns, templates, better defaults, contextual configuration
- [ ] Replace raw ID references with selectable options where applicable
- [ ] Improve configuration validation and user feedback

**Agentic Capabilities**
- [ ] Validate conversation memory works correctly across turns
- [ ] Validate autonomous decision-making in workflows (conditions, branching)
- [ ] Implement tool use within agentic nodes

**Integrations**
- [ ] MCP client support — workflows can consume MCP server tools
- [ ] Complete HTTP webhook integration (currently placeholder)
- [ ] Evaluate and add high-value integrations

**Security**
- [ ] Org-level data isolation — users cannot access other orgs' resources
- [ ] Audit all queries for proper org scoping

**Core Reliability**
- [ ] Integration tests for workflow execution paths
- [ ] Unit tests for node processors
- [ ] Tests for conversation server state machine
- [ ] Tests for credential encryption round-trip

### Out of Scope

<!-- Explicit boundaries. Includes reasoning to prevent re-adding. -->

- RBAC (granular permissions) — org isolation sufficient for v1, revisit in v2
- Token tracking/budgets — useful but not blocking initial users, v2
- MCP server (exposing platform as MCP interface) — only client consumption needed
- Mobile app — web-first

## Context

**Existing Codebase:**
- Elixir/Phoenix 1.8.3 with LiveView 1.1.0
- PostgreSQL with Ecto, Oban for background jobs
- Codebase analysis available in `.planning/codebase/`

**Known Technical Debt:**
- Many node types defined in `node_types.ex` but processors not implemented
- AIPrompt node hardcoded to LM Studio instead of using credentials
- No test coverage on critical execution paths
- Config key format inconsistency (atoms vs strings) in node processors
- See `.planning/codebase/CONCERNS.md` for full audit

**Target Users:**
- Business analysts who understand logic flows
- Product managers building internal tools
- Entrepreneurs automating business processes
- Developers at startups and enterprises

## Constraints

- **Tech stack**: Elixir/Phoenix/LiveView — already built, continue with this
- **Architecture**: Multi-tenant with org-level isolation — already in place
- **LLM providers**: Must support multiple providers (Anthropic, OpenAI-compatible, others via credentials)

## Key Decisions

<!-- Decisions that constrain future work. Add throughout project lifecycle. -->

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| Elixir/Phoenix stack | Concurrency, fault tolerance, LiveView for real-time UI | — Pending |
| DAG-based workflow model | Flexible enough for both linear pipelines and branching logic | — Pending |
| MCP client only (not server) | Focus on consuming tools, not exposing platform as tool | — Pending |
| Defer RBAC to v2 | Org isolation sufficient for initial users | — Pending |
| Defer token tracking to v2 | Not blocking for initial users | — Pending |

---
*Last updated: 2026-01-22 after initialization*
