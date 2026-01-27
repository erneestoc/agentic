# Requirements: Agentic v2.0

**Defined:** 2026-01-25
**Core Value:** Non-developers can build flexible, intelligent automation workflows through a visual interface that "just works"

## v2.0 Requirements

Requirements for v2.0 milestone: AI-Native Commerce & Knowledge. Each maps to roadmap phases.

### Knowledge Infrastructure

- [x] **KNOW-01**: User can upload documents (PDF, text, markdown) to a knowledge base
- [x] **KNOW-02**: System automatically chunks and embeds uploaded documents
- [x] **KNOW-03**: User can view list of knowledge sources and their status
- [x] **KNOW-04**: User can delete a knowledge source and its indexed content
- [x] **KNOW-05**: Workflow can query knowledge base with semantic search
- [x] **KNOW-06**: Knowledge query returns relevant chunks with source attribution
- [x] **KNOW-07**: System supports hybrid search (semantic + keyword) for knowledge queries
- [ ] **KNOW-08**: User can connect an API endpoint as a knowledge source
- [ ] **KNOW-09**: System caches API responses with configurable TTL
- [ ] **KNOW-10**: User can configure a web crawler to index external URLs
- [ ] **KNOW-11**: Web crawler respects robots.txt and rate limits
- [x] **KNOW-12**: Knowledge sources are org-scoped (multi-tenant isolation)
- [x] **KNOW-13**: System sanitizes ingested content to prevent prompt injection

### Conversational Commerce

- [x] **COMM-01**: User can store Stripe API credentials securely
- [x] **COMM-02**: Workflow can create Stripe Payment Links with line items and metadata
- [x] **COMM-03**: Webhook trigger fires when Stripe checkout.session.completed
- [x] **COMM-04**: AI agent can call create_payment_link tool during conversation
- [x] **COMM-05**: AI agent can check order status via API tools
- [x] **COMM-06**: User can create lead qualification workflows with BANT extraction
- [x] **COMM-07**: AI Extract node structures lead data from conversation history

### Natural Language Builder

- [ ] **NLBLD-01**: User can describe a workflow in natural language
- [ ] **NLBLD-02**: System generates valid workflow JSON from natural language description
- [ ] **NLBLD-03**: Generated workflow appears in visual editor for validation
- [ ] **NLBLD-04**: Builder asks clarifying questions when intent is ambiguous
- [ ] **NLBLD-05**: Builder offers multiple options (like a wizard) for unclear decisions
- [ ] **NLBLD-06**: User can refine workflow through multi-turn conversation
- [ ] **NLBLD-07**: Builder shows available integrations and suggests relevant ones
- [ ] **NLBLD-08**: Builder explains what was generated and why
- [ ] **NLBLD-09**: Builder validates generated workflow before presenting (node types, edges, configs)
- [ ] **NLBLD-10**: Generated workflows can be saved and executed like manually-built ones

## Future Requirements

Deferred to v2.1+. Tracked but not in current roadmap.

### Enhanced Commerce

- **COMM-08**: Shopify OAuth integration for product catalog
- **COMM-09**: WhatsApp multi-product messages with catalog browsing
- **COMM-10**: Cart state management in conversation memory
- **COMM-11**: Cart abandonment recovery workflow templates
- **COMM-12**: HubSpot credential type and lead sync templates
- **COMM-13**: Salesforce credential type and lead sync templates

### Enterprise Features

- **ENTR-01**: RBAC with granular permissions
- **ENTR-02**: Token usage tracking and budgets per organization
- **ENTR-03**: Audit logs for all workflow executions and changes

### Advanced Nodes

- **NODE-01**: Code node with Lua sandbox for user-defined scripts

### Additional Channels

- **CHAN-01**: Telegram send/receive integration

### Platform Expansion

- **PLAT-01**: MCP server interface (expose workflows as MCP tools)
- **PLAT-02**: API for programmatic workflow management

## Out of Scope

Explicitly excluded. Documented to prevent scope creep.

| Feature | Reason |
|---------|--------|
| Stripe Connect (marketplace payments) | High complexity, premature for v2.0 |
| Native WhatsApp Payments | Only 3 countries (Brazil, India, Singapore) |
| WhatsApp Flows builder | Complex multi-screen forms, AI conversation handles this better |
| GraphRAG / knowledge graphs | 3-5x complexity for marginal gain, hybrid search sufficient |
| Real-time agent takeover | Notification-based handoff sufficient initially |
| Bidirectional CRM sync | One-way push covers 90% of use cases |
| PDF quote generation | Adds friction; text + Payment Link simpler |
| Web crawler UI | API/code-based config sufficient for v2.0 |
| Workflow marketplace | Premature community feature, requires user base |
| 8000+ integrations | Can't compete with Zapier on breadth, focus on depth |
| Self-hosting option | n8n owns this market, SaaS-only simplifies operations |
| Full code IDE | Contradicts non-developer target |

## Traceability

Which phases cover which requirements. Updated during roadmap creation.

| Requirement | Phase | Status |
|-------------|-------|--------|
| KNOW-01 | Phase 10 | Complete |
| KNOW-02 | Phase 10 | Complete |
| KNOW-03 | Phase 10 | Complete |
| KNOW-04 | Phase 10 | Complete |
| KNOW-05 | Phase 11 | Complete |
| KNOW-06 | Phase 11 | Complete |
| KNOW-07 | Phase 11 | Complete |
| KNOW-08 | Phase 17 | Pending |
| KNOW-09 | Phase 17 | Pending |
| KNOW-10 | Phase 17 | Pending |
| KNOW-11 | Phase 17 | Pending |
| KNOW-12 | Phase 10 | Complete |
| KNOW-13 | Phase 10 | Complete |
| COMM-01 | Phase 12 | Complete |
| COMM-02 | Phase 12 | Complete |
| COMM-03 | Phase 12 | Complete |
| COMM-04 | Phase 13 | Complete |
| COMM-05 | Phase 13 | Complete |
| COMM-06 | Phase 13 | Complete |
| COMM-07 | Phase 13 | Complete |
| NLBLD-01 | Phase 14 | Pending |
| NLBLD-02 | Phase 14 | Pending |
| NLBLD-03 | Phase 14 | Pending |
| NLBLD-04 | Phase 15 | Pending |
| NLBLD-05 | Phase 15 | Pending |
| NLBLD-06 | Phase 15 | Pending |
| NLBLD-07 | Phase 16 | Pending |
| NLBLD-08 | Phase 16 | Pending |
| NLBLD-09 | Phase 16 | Pending |
| NLBLD-10 | Phase 16 | Pending |

**Coverage:**
- v2.0 requirements: 30 total
- Mapped to phases: 30
- Unmapped: 0

---
*Requirements defined: 2026-01-25*
*Last updated: 2026-01-27 after Phase 13 completion*
