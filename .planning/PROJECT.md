# Agentic

## What This Is

An agentic workflow automation platform (SaaS) where technical-adjacent non-developers — business analysts, product managers, entrepreneurs, developers — can visually build AI-powered workflows. Users create automations that handle conversational interfaces, process documents, connect to external APIs and tools, and make autonomous decisions, all without writing code.

## Core Value

Non-developers can build flexible, intelligent automation workflows through a visual interface that "just works" — reliable execution, intuitive configuration, and genuine agentic capabilities.

## Requirements

### Validated

<!-- Shipped and confirmed valuable. -->

**Foundation (existing)**
- ✓ Workflow DAG engine with node-based execution — existing
- ✓ Visual workflow builder with drag-and-drop — existing
- ✓ Multi-LLM support (Anthropic, OpenAI-compatible) — existing
- ✓ Conversation system with multi-turn memory — existing
- ✓ Trigger types: webhook, schedule, email — existing
- ✓ Node processors: LLM chat, HTTP request, conditions, WhatsApp, AI assistant — existing
- ✓ Credential management with encryption — existing
- ✓ Multi-tenant architecture with organizations — existing
- ✓ Context passing between workflow nodes — existing

**v1.0 Node Completeness**
- ✓ Loop node iterates over arrays — v1.0
- ✓ Switch node routes based on value matching — v1.0
- ✓ Parse JSON node extracts values — v1.0
- ✓ Merge node combines parallel branches — v1.0
- ✓ AI Classify node categorizes with LLM — v1.0
- ✓ AI Extract node extracts structured data — v1.0
- ✓ Extract Text node (OCR/PDF) — v1.0
- ✓ AIPrompt uses credential system — v1.0
- ✓ Edge condition evaluation (5 types) — v1.0

**v1.0 Integrations**
- ✓ MCP client integration (tool discovery and execution) — v1.0
- ✓ HTTP webhook triggers workflows — v1.0
- ✓ Inbound email triggers via SendGrid — v1.0
- ✓ Slack send/receive with OAuth — v1.0
- ✓ SMS via Twilio — v1.0

**v1.0 User Experience**
- ✓ Node config UI with dropdowns, templates, defaults — v1.0
- ✓ Template library with 11 workflows + clone — v1.0
- ✓ Workflow testing with dry run mode — v1.0
- ✓ Version history with restore — v1.0
- ✓ Variable picker for node configuration — v1.0

**v1.0 Agentic Capabilities**
- ✓ Conversation memory across turns — v1.0
- ✓ Agent nodes with autonomous tool calling — v1.0
- ✓ Configurable iteration limits and cost caps — v1.0
- ✓ Semantic history search (pgvector) — v1.0

**v1.0 Security & Reliability**
- ✓ Org-scoped database queries (audit complete) — v1.0
- ✓ Credential decryption errors raised — v1.0
- ✓ Workflow execution integration tests — v1.0
- ✓ Conversation server state machine tests — v1.0
- ✓ CI pipeline (GitHub Actions) — v1.0

### Active

<!-- Current scope. Building toward these for v2. -->

**v2.0: AI-Native Commerce & Knowledge**
- [ ] Knowledge bases with multi-source ingestion (documents, APIs, web crawlers)
- [ ] Knowledge-aware workflows (any node can query knowledge)
- [ ] Conversational commerce flows (catalog → qualify → payment link)
- [ ] Natural language workflow builder
- [ ] Stripe/payment integration for transactional workflows
- [ ] Competitive feature parity (research-driven gap closure)

**Deferred (v2.1+)**
- [ ] RBAC with granular permissions
- [ ] Token usage tracking and budgets per organization
- [ ] Audit logs for all workflow executions and changes
- [ ] Code node with Lua sandbox for user-defined scripts
- [ ] Telegram send/receive integration
- [ ] MCP server interface (expose workflows as MCP tools)
- [ ] API for programmatic workflow management

## Current Milestone: v2.0 AI-Native Commerce & Knowledge

**Goal:** Build differentiated AI-native automation that competes with Zapier/n8n through knowledge-powered workflows, conversational commerce, and natural language building — research-driven to find and exploit competitive gaps.

**Target features:**
- Knowledge infrastructure (multi-source: docs, APIs, web crawlers)
- Conversational commerce with payment integration
- Natural language workflow builder (validates own platform)
- Competitive gap closure based on research

### Out of Scope

<!-- Explicit boundaries. Includes reasoning to prevent re-adding. -->

- Mobile app — web-first, PWA sufficient for mobile access
- Real-time collaboration — single-user editing sufficient
- Custom node SDK — internal nodes sufficient, ecosystem later
- On-premise deployment — SaaS-only simplifies operations

## Context

**Current State (post v1.0):**
- ~349K lines of Elixir/Phoenix code
- 26 node types fully implemented
- 11 workflow templates available
- 138 tests covering critical paths
- CI pipeline with test/format/credo/dialyzer

**Tech Stack:**
- Elixir/Phoenix 1.8.3 with LiveView 1.1.0
- PostgreSQL with Ecto, pgvector, Oban
- Dependencies: hermes_mcp, ex_twilio, slack_elixir, exjsonpath, ex_json_schema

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
| Elixir/Phoenix stack | Concurrency, fault tolerance, LiveView for real-time UI | ✓ Good |
| DAG-based workflow model | Flexible enough for both linear pipelines and branching logic | ✓ Good |
| MCP client only (not server) | Focus on consuming tools, not exposing platform as tool | ✓ Good (v1.0), server in v2 |
| Defer RBAC to v2 | Org isolation sufficient for initial users | ✓ Good |
| Defer token tracking to v2 | Not blocking for initial users | ✓ Good |
| Fail-open for unknown edge conditions | Backward compatibility for custom/future condition types | ✓ Good |
| Loop processor signals intent with __loop__ flag | Executor handles actual iteration, clean separation | ✓ Good |
| Merge uses shallow merge with last-wins | Edge definition order determines precedence | ✓ Good |
| Static template storage (module attributes) | Templates are curated, no database needed | ✓ Good |
| Phoenix.Token for OAuth state | CSRF protection with 10-minute expiry | ✓ Good |
| pgvector with HNSW index | Fast semantic similarity search | ✓ Good |

---
*Last updated: 2026-01-25 after v2.0 milestone start*
