# Roadmap: Agentic v2.0

**Milestone:** v2.0 AI-Native Commerce & Knowledge
**Created:** 2026-01-25
**Phases:** 11 (10-17, includes 13.1, 13.2, and 13.3 insertions)

## Phase Overview

| # | Phase | Goal | Requirements | Success Criteria |
|---|-------|------|--------------|------------------|
| 10 | Knowledge Foundation | Users can build knowledge bases from documents | KNOW-01, KNOW-02, KNOW-03, KNOW-04, KNOW-12, KNOW-13 | 4 criteria |
| 11 | Knowledge Workflow Integration | Workflows can query knowledge with intelligent search | KNOW-05, KNOW-06, KNOW-07 | 3 criteria |
| 12 | Stripe Integration | Users can accept payments through workflows | COMM-01, COMM-02, COMM-03 | 3 criteria |
| 13 | Commerce Agents | AI agents can conduct commerce conversations | COMM-04, COMM-05, COMM-06, COMM-07 | 4 criteria |
| 13.1 | Verify Implementation & Test Coverage | All logic verified, UI wired, 80%+ coverage | VERIFY-01, VERIFY-02, VERIFY-03, VERIFY-04 | 4 criteria |
| 13.2 | v1.0 Test Coverage | Test v1.0 modules to reach true 80%+ overall coverage | COVER-01, COVER-02 | 2 criteria |
| 13.3 | Testability Architecture | DI patterns + mock infrastructure for 80%+ coverage | TESTARCH-01, TESTARCH-02, TESTARCH-03 | 4 criteria |
| 14 | NL Builder Core | Users can create workflows by describing them | NLBLD-01, NLBLD-02, NLBLD-03 | 3 criteria |
| 15 | NL Builder Intelligence | Builder guides users through ambiguous decisions | NLBLD-04, NLBLD-05, NLBLD-06 | 3 criteria |
| 16 | NL Builder Polish | Builder produces production-ready workflows | NLBLD-07, NLBLD-08, NLBLD-09, NLBLD-10 | 4 criteria |
| 17 | Advanced Knowledge Sources | Users can connect APIs and web crawlers as knowledge | KNOW-08, KNOW-09, KNOW-10, KNOW-11 | 4 criteria |

## Phase Details

### Phase 10: Knowledge Foundation

**Goal:** Users can build knowledge bases from documents with automatic processing and multi-tenant isolation.

**Requirements:**
- KNOW-01: User can upload documents (PDF, text, markdown) to a knowledge base
- KNOW-02: System automatically chunks and embeds uploaded documents
- KNOW-03: User can view list of knowledge sources and their status
- KNOW-04: User can delete a knowledge source and its indexed content
- KNOW-12: Knowledge sources are org-scoped (multi-tenant isolation)
- KNOW-13: System sanitizes ingested content to prevent prompt injection

**Success Criteria:**
1. User can upload a PDF and see it appear in knowledge sources list with "processing" then "ready" status
2. User can view all knowledge sources for their organization and see document count, chunk count, last updated
3. User can delete a knowledge source and confirm all indexed content is removed
4. User in one organization cannot see or access knowledge sources from another organization

**Dependencies:** None (foundation phase)

**Plans:** 6 plans

Plans:
- [x] 10-01-PLAN.md — Data models, migration, Knowledge context
- [x] 10-02-PLAN.md — TDD: Content sanitizer for prompt injection prevention
- [x] 10-03-PLAN.md — TDD: Recursive text chunker
- [x] 10-04-PLAN.md — Document processor worker with extraction/embedding
- [x] 10-05-PLAN.md — LiveView UI with upload, list, delete
- [x] 10-06-PLAN.md — Gap closure: Fix multi-tenant security in getters

---

### Phase 11: Knowledge Workflow Integration

**Goal:** AI assistants can autonomously search knowledge bases using hybrid search (semantic + keyword) during conversations, with source attribution for debugging.

**Requirements:**
- KNOW-05: Workflow can query knowledge base with semantic search
- KNOW-06: Knowledge query returns relevant chunks with source attribution
- KNOW-07: System supports hybrid search (semantic + keyword) for knowledge queries

**Success Criteria:**
1. User can add a "Knowledge Query" node to a workflow and configure it to search a specific knowledge base
2. Knowledge query results include the source document name and chunk location for each result
3. User can choose between semantic-only, keyword-only, or hybrid search modes in node configuration

**Dependencies:** Phase 10

**Plans:** 5 plans

Plans:
- [x] 11-01-PLAN.md — Database infrastructure (tsvector, GIN index, join table, hybrid search SQL function)
- [x] 11-02-PLAN.md — TDD: Hybrid search engine (Knowledge.Search module)
- [x] 11-03-PLAN.md — Agent-knowledge source association (join schema, context functions)
- [x] 11-04-PLAN.md — Knowledge tool integration (ToolRegistry executor, AI Assistant wiring)
- [x] 11-05-PLAN.md — Agent knowledge source management UI

---

### Phase 12: Stripe Integration

**Goal:** Users can accept payments through workflows using Stripe Payment Links and webhooks.

**Requirements:**
- COMM-01: User can store Stripe API credentials securely
- COMM-02: Workflow can create Stripe Payment Links with line items and metadata
- COMM-03: Webhook trigger fires when Stripe checkout.session.completed

**Success Criteria:**
1. User can add Stripe credentials and see them in the credentials list with masked API key
2. User can configure a node to create a Payment Link with price, quantity, and metadata and receive a checkout URL
3. Workflow triggers automatically when a Stripe checkout completes, receiving payment details in trigger context

**Dependencies:** None (can parallel with Phase 10-11)

**Plans:** 4 plans

Plans:
- [x] 12-01-PLAN.md — Stripe dependency, adapter, and credential support
- [x] 12-02-PLAN.md — Payment Link node processor, type definition, and tool registry
- [x] 12-03-PLAN.md — Webhook handler, trigger type, and idempotency
- [x] 12-04-PLAN.md — Stripe trigger node type and unit tests

---

### Phase 13: Commerce Agents

**Goal:** AI agents can conduct commerce conversations including payment creation and order inquiries.

**Requirements:**
- COMM-04: AI agent can call create_payment_link tool during conversation
- COMM-05: AI agent can check order status via API tools
- COMM-06: User can create lead qualification workflows with BANT extraction
- COMM-07: AI Extract node structures lead data from conversation history

**Success Criteria:**
1. AI agent can generate and share a payment link during natural conversation when user is ready to purchase
2. AI agent can retrieve and report order/payment status when user asks about their order
3. User can create a workflow that extracts Budget, Authority, Need, Timeline from conversation transcripts
4. AI Extract node outputs structured JSON with lead qualification fields from unstructured conversation text

**Dependencies:** Phase 12

**Plans:** 4 plans

Plans:
- [x] 13-01-PLAN.md — Order status backend (Stripe adapter + tool registry)
- [x] 13-02-PLAN.md — AI Extract credential config + BANT template
- [x] 13-03-PLAN.md — Stripe tool injection in AIAssistant + agent config UI
- [x] 13-04-PLAN.md — Commerce agent tests

---

### Phase 13.1: Verify Implementation & Test Coverage (INSERTED)

**Goal:** Verify all logic created in Phases 10-13 is correctly implemented, plugged into the UI, and has comprehensive unit tests. Achieve 80%+ code coverage trending to 90%, with all critical paths covered.

**Requirements:**
- VERIFY-01: All modules from Phases 10-13 have unit tests covering critical paths
- VERIFY-02: Code coverage (excoveralls) reaches 80%+ overall, 90%+ on new modules
- VERIFY-03: All UI components are correctly wired to their backend logic
- VERIFY-04: mix test passes with zero failures (fix pre-existing failures)

**Success Criteria:**
1. `mix test` passes with zero failures across the entire test suite
2. `mix coveralls` reports 80%+ line coverage, with Phase 10-13 modules at 90%+
3. All knowledge, commerce, and Stripe features are exercised end-to-end by tests
4. Pre-existing test failures (5 web controller tests) are resolved

**Dependencies:** Phase 13

**Plans:** 8 plans

Plans:
- [x] 13.1-01-PLAN.md — Install excoveralls + fix 5 pre-existing test failures
- [x] 13.1-02-PLAN.md — Knowledge context expanded tests + schema module tests
- [x] 13.1-03-PLAN.md — OpenAI embeddings provider + DocumentProcessor worker tests
- [x] 13.1-04-PLAN.md — Stripe adapter success paths + CreatePaymentLink processor tests
- [x] 13.1-05-PLAN.md — AIExtract processor + AIAssistant tool building tests
- [x] 13.1-06-PLAN.md — ToolRegistry execution + NodeTypes Phase 12-13 tests
- [x] 13.1-07-PLAN.md — Knowledge LiveView + WebhookController tests
- [x] 13.1-08-PLAN.md — Coverage audit + final verification

---

### Phase 13.2: v1.0 Test Coverage (INSERTED)

**Goal:** Write tests for v1.0 modules (LiveViews, controllers, integrations, execution engine) to bring real overall code coverage from 28.9% to 80%+ without artificial exclusions in coveralls.json.

**Requirements:**
- COVER-01: Overall `mix coveralls` reaches 80%+ with only test/ and deps/ excluded
- COVER-02: All v1.0 LiveViews, controllers, and core execution modules have basic test coverage

**Success Criteria:**
1. `mix coveralls` reports 80%+ line coverage with coveralls.json only excluding test/ and deps/
2. All major v1.0 modules (workflow LiveViews, execution engine, integrations) have at least mount/smoke tests

**Dependencies:** Phase 13.1

**Plans:** 12 plans (8 initial + 4 gap closure)

Plans:
- [x] 13.2-01-PLAN.md — Factories + context tests (Workflows, Agents, Conversations)
- [x] 13.2-02-PLAN.md — Context tests (Credentials, Integrations, Executions, MCP)
- [x] 13.2-03-PLAN.md — Pure-function node processor tests (Condition, Switch, ParseJson, TransformData, triggers)
- [x] 13.2-04-PLAN.md — External-dep node processor tests (AIPrompt, AIClassify, Agent, HTTPRequest, messaging)
- [x] 13.2-05-PLAN.md — LiveView mount tests (Workflow, Agent, Dashboard)
- [x] 13.2-06-PLAN.md — LiveView mount tests (Conversation, Execution, Integration, Resources, Templates)
- [x] 13.2-07-PLAN.md — Infrastructure tests (WorkflowExecutor, webhooks, plugs, adapters, Anthropic)
- [x] 13.2-08-PLAN.md — Coverage verification + coveralls.json cleanup
- [x] 13.2-09-PLAN.md — Gap closure: LLM mock injection for AI processors
- [x] 13.2-10-PLAN.md — Gap closure: LiveComponent test harness
- [x] 13.2-11-PLAN.md — Gap closure: MCP and external service mocks
- [x] 13.2-12-PLAN.md — Gap closure: Final verification + 80% target

---

### Phase 13.3: Testability Architecture (INSERTED)

**Goal:** Implement architectural changes (dependency injection, adapter patterns, mock infrastructure) to enable comprehensive testing of external-dependency modules, then achieve 80%+ coverage.

**Requirements:**
- TESTARCH-01: All LLM-dependent modules use injectable adapters for testing
- TESTARCH-02: MCP, messaging, and external API integrations have mock implementations
- TESTARCH-03: Overall `mix coveralls` reaches 80%+ with comprehensive integration tests

**Success Criteria:**
1. LLM modules (AIPrompt, AIClassify, AIAssistant, AIExtract) can be tested with mocked responses via DI
2. External services (Twilio, Slack, MCP servers) have test adapters that don't require live connections
3. `mix coveralls` reports 80%+ line coverage with only test/ and deps/ excluded
4. All integration test paths exercise real module logic with mocked external dependencies

**Dependencies:** Phase 13.2

**Plans:** 5 plans

Plans:
- [x] 13.3-01-PLAN.md — MemorySearch DI + tests with mocked embeddings
- [x] 13.3-02-PLAN.md — Messaging adapter base_url config + Bypass tests
- [x] 13.3-03-PLAN.md — MCP ConnectionManager expanded tests
- [x] 13.3-04-PLAN.md — Messaging processor integration tests
- [x] 13.3-05-PLAN.md — Final coverage verification

---

### Phase 14: NL Builder Core

**Goal:** Users can create workflows by describing them in natural language and see the result in the visual editor.

**Requirements:**
- NLBLD-01: User can describe a workflow in natural language
- NLBLD-02: System generates valid workflow JSON from natural language description
- NLBLD-03: Generated workflow appears in visual editor for validation

**Success Criteria:**
1. User can type a workflow description like "When I receive an email, summarize it and send to Slack" into a chat interface
2. System generates a complete workflow with correct node types, connections, and basic configuration
3. Generated workflow appears in the visual editor where user can view, modify, and save it

**Dependencies:** None (needs stable workflow schema, which exists from v1.0)

**Plans:** 7 plans

Plans:
- [ ] 14-01-PLAN.md — NL Builder session schema + discovery tools
- [ ] 14-02-PLAN.md — LLM streaming infrastructure
- [ ] 14-03-PLAN.md — Workflow manipulation tools
- [ ] 14-04-PLAN.md — Create page LiveView with chat interface
- [ ] 14-05-PLAN.md — NL Builder agent wiring
- [ ] 14-06-PLAN.md — Chat panel for workflow editor
- [ ] 14-07-PLAN.md — End-to-end verification

---

### Phase 15: NL Builder Intelligence

**Goal:** Builder guides users through ambiguous decisions with clarifying questions and options.

**Requirements:**
- NLBLD-04: Builder asks clarifying questions when intent is ambiguous
- NLBLD-05: Builder offers multiple options (like a wizard) for unclear decisions
- NLBLD-06: User can refine workflow through multi-turn conversation

**Success Criteria:**
1. When user says "notify me when something happens", builder asks what event and notification channel they want
2. When user describes a workflow that could use email or Slack, builder presents both options with tradeoffs
3. User can say "add error handling" or "change the trigger to webhook" and see the workflow update accordingly

**Dependencies:** Phase 14

**Plans:** TBD

---

### Phase 16: NL Builder Polish

**Goal:** Builder produces production-ready workflows with validation, integration awareness, and clear explanations.

**Requirements:**
- NLBLD-07: Builder shows available integrations and suggests relevant ones
- NLBLD-08: Builder explains what was generated and why
- NLBLD-09: Builder validates generated workflow before presenting (node types, edges, configs)
- NLBLD-10: Generated workflows can be saved and executed like manually-built ones

**Success Criteria:**
1. Builder shows which integrations are configured and suggests "You could use Slack since you have it connected" when relevant
2. After generating, builder explains "I created a webhook trigger that sends to your AI assistant, which then posts to Slack because..."
3. Builder catches invalid workflows (missing required config, disconnected nodes) before showing to user
4. User can click "Save and Enable" on a generated workflow and it executes on the next trigger

**Dependencies:** Phase 15

**Plans:** TBD

---

### Phase 17: Advanced Knowledge Sources

**Goal:** Users can connect APIs and web crawlers as knowledge sources with caching and responsible crawling.

**Requirements:**
- KNOW-08: User can connect an API endpoint as a knowledge source
- KNOW-09: System caches API responses with configurable TTL
- KNOW-10: User can configure a web crawler to index external URLs
- KNOW-11: Web crawler respects robots.txt and rate limits

**Success Criteria:**
1. User can add an API endpoint URL and see its response data indexed as searchable knowledge
2. User can configure cache TTL and see "cached" vs "live" status, with manual refresh option
3. User can specify a starting URL and crawl depth, then see discovered pages listed as knowledge sources
4. Crawler skips URLs disallowed by robots.txt and pauses between requests to respect rate limits

**Dependencies:** Phase 11

**Plans:** TBD

---

## Progress

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 10. Knowledge Foundation | 6/6 | Complete | 2026-01-25 |
| 11. Knowledge Workflow Integration | 5/5 | Complete | 2026-01-26 |
| 12. Stripe Integration | 4/4 | Complete | 2026-01-26 |
| 13. Commerce Agents | 4/4 | Complete | 2026-01-27 |
| 13.1. Verify Implementation & Test Coverage | 8/8 | Complete | 2026-01-28 |
| 13.2. v1.0 Test Coverage | 12/12 | Complete | 2026-01-28 |
| 13.3. Testability Architecture | 5/5 | Complete | 2026-01-28 |
| 14. NL Builder Core | 0/7 | Planning | - |
| 15. NL Builder Intelligence | 0/TBD | Not started | - |
| 16. NL Builder Polish | 0/TBD | Not started | - |
| 17. Advanced Knowledge Sources | 0/TBD | Not started | - |

---
*Roadmap created: 2026-01-25*
