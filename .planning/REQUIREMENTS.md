# Requirements: Agentic

**Defined:** 2026-01-22
**Core Value:** Non-developers can build flexible, intelligent automation workflows through a visual interface that "just works"

## v1 Requirements

Requirements for production-ready release. Each maps to roadmap phases.

### Node Completeness

- [x] **NODE-01**: Loop node can iterate over arrays/collections and execute child nodes for each item
- [x] **NODE-02**: Switch node can route execution to multiple branches based on value matching
- [x] **NODE-03**: Parse JSON node can extract values from JSON using path expressions
- [x] **NODE-04**: Merge node can combine outputs from parallel branches into single context
- [x] **NODE-05**: AI Classify node can categorize input into predefined categories using LLM
- [x] **NODE-06**: AI Extract node can extract structured data from unstructured text using LLM
- [x] **NODE-07**: Extract Text node can convert documents (PDF, images) to text via OCR
- [x] **NODE-08**: AIPrompt node uses credential system instead of hardcoded config
- [x] **NODE-09**: Edge condition evaluation works correctly for conditional routing

### Integrations

- [x] **INTG-01**: Workflows can discover and call tools from MCP servers
- [x] **INTG-02**: HTTP webhook handler triggers workflows correctly (fix placeholder)
- [x] **INTG-03**: Inbound emails can trigger workflows with email content as input
- [x] **INTG-04**: Workflows can send and receive Slack messages
- [x] **INTG-05**: Workflows can send SMS messages

### User Experience

- [x] **UX-01**: Each node type has polished configuration UI (dropdowns, templates, contextual defaults)
- [x] **UX-02**: Users can browse and clone workflow templates (minimum 10 templates)
- [x] **UX-03**: Users can test workflows with sample data before deploying
- [x] **UX-04**: Users can view and restore previous versions of workflows

### Agentic Capabilities

- [x] **AGNT-01**: Conversation memory persists correctly across multiple turns
- [x] **AGNT-02**: Agent nodes can autonomously call tools (HTTP, MCP) based on context
- [x] **AGNT-03**: Agentic execution has configurable iteration limits and cost caps
- [x] **AGNT-04**: Agents can search conversation history semantically (vector similarity)

### Security & Reliability

- [x] **SEC-01**: All database queries are properly scoped to organization (audit complete)
- [x] **SEC-02**: Credential decryption failures raise errors instead of silent fallback
- [x] **SEC-03**: Workflow execution paths have integration test coverage
- [x] **SEC-04**: Conversation server state machine has test coverage

## v2 Requirements

Deferred to future release. Tracked but not in current roadmap.

### Advanced Nodes

- **NODE-10**: Code node allows user-defined Lua scripts in secure sandbox

### Additional Channels

- **INTG-06**: Workflows can send and receive Telegram messages

### Enterprise Features

- **ENT-01**: Role-based access control (RBAC) with granular permissions
- **ENT-02**: Token usage tracking and budgets per organization
- **ENT-03**: Audit logs for all workflow executions and changes
- **ENT-04**: Multi-region deployment support

### Platform Expansion

- **PLAT-01**: MCP server interface (expose workflows as MCP tools)
- **PLAT-02**: API for programmatic workflow management
- **PLAT-03**: Natural language workflow builder (describe automation in words)

## Out of Scope

Explicitly excluded. Documented to prevent scope creep.

| Feature | Reason |
|---------|--------|
| Mobile app | Web-first, mobile not needed for target users |
| Real-time collaboration | Single-user editing sufficient for v1 |
| Custom node SDK | Internal nodes sufficient, third-party ecosystem later |
| On-premise deployment | SaaS-only for v1, simplifies operations |

## Traceability

Which phases cover which requirements. Updated during roadmap creation.

| Requirement | Phase | Status |
|-------------|-------|--------|
| NODE-01 | Phase 2 | Complete |
| NODE-02 | Phase 2 | Complete |
| NODE-03 | Phase 2 | Complete |
| NODE-04 | Phase 2 | Complete |
| NODE-05 | Phase 3 | Complete |
| NODE-06 | Phase 3 | Complete |
| NODE-07 | Phase 6 | Complete |
| NODE-08 | Phase 1 | Complete |
| NODE-09 | Phase 1 | Complete |
| INTG-01 | Phase 4 | Complete |
| INTG-02 | Phase 7 | Complete |
| INTG-03 | Phase 7 | Complete |
| INTG-04 | Phase 7 | Complete |
| INTG-05 | Phase 7 | Complete |
| UX-01 | Phase 8 | Complete |
| UX-02 | Phase 8 | Complete |
| UX-03 | Phase 8 | Complete |
| UX-04 | Phase 8 | Complete |
| AGNT-01 | Phase 5 | Complete |
| AGNT-02 | Phase 5 | Complete |
| AGNT-03 | Phase 5 | Complete |
| AGNT-04 | Phase 5 | Complete |
| SEC-01 | Phase 1 | Complete |
| SEC-02 | Phase 1 | Complete |
| SEC-03 | Phase 9 | Complete |
| SEC-04 | Phase 9 | Complete |

**Coverage:**
- v1 requirements: 26 total
- Mapped to phases: 26
- Unmapped: 0

---
*Requirements defined: 2026-01-22*
*Last updated: 2026-01-24 after Phase 9 completion — ALL v1 REQUIREMENTS COMPLETE*
