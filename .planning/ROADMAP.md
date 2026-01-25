# Roadmap: Agentic

## Overview

This roadmap transforms the existing Elixir/Phoenix workflow automation platform into a production-ready agentic automation SaaS. The journey progresses from foundation hardening (fixing credential issues and completing core execution logic), through node completion and MCP integration, to full agentic capabilities with autonomous tool use. The final phases add document processing, communication channels, polished UX, and comprehensive test coverage.

## Phases

**Phase Numbering:**
- Integer phases (1, 2, 3): Planned milestone work
- Decimal phases (2.1, 2.2): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

- [x] **Phase 1: Foundation Hardening** - Fix security gaps and complete core execution logic
- [x] **Phase 2: Core Control Nodes** - Implement loop, switch, parse_json, merge processors
- [x] **Phase 3: AI Nodes** - Add AI classify and extract nodes for intelligent processing
- [x] **Phase 4: MCP Integration** - Enable workflows to consume external tools via MCP
- [x] **Phase 5: Agentic Execution** - Implement autonomous agent loop with tool use
- [x] **Phase 6: Document Processing** - Add OCR and PDF text extraction capabilities
- [x] **Phase 7: Communication Channels** - Complete webhook, email, Slack, SMS integrations
- [x] **Phase 8: User Experience** - Polish node UX, add templates, testing, versioning
- [x] **Phase 9: Security & Testing** - Comprehensive test coverage for critical paths

## Phase Details

### Phase 1: Foundation Hardening
**Goal**: Users can rely on secure credential handling and correct conditional workflow execution
**Depends on**: Nothing (first phase)
**Requirements**: NODE-08, NODE-09, SEC-01, SEC-02
**Success Criteria** (what must be TRUE):
  1. AIPrompt node successfully retrieves and uses credentials from the credential system
  2. Workflows with conditional edges route execution correctly based on edge conditions
  3. All database queries return only resources belonging to the user's organization
  4. Credential decryption failures raise visible errors instead of returning empty config
**Plans**: 3 plans

Plans:
- [x] 01-01-PLAN.md - Fix credential error handling (SEC-02)
- [x] 01-02-PLAN.md - AIPrompt uses credential system (NODE-08)
- [x] 01-03-PLAN.md - Edge conditions + org-scoping audit (NODE-09, SEC-01)

### Phase 2: Core Control Nodes
**Goal**: Users can build workflows with iteration, branching, data transformation, and parallel execution
**Depends on**: Phase 1
**Requirements**: NODE-01, NODE-02, NODE-03, NODE-04
**Success Criteria** (what must be TRUE):
  1. Loop node iterates over an array and executes downstream nodes for each item
  2. Switch node routes to different branches based on matching a value against cases
  3. Parse JSON node extracts values from JSON payloads using path expressions
  4. Merge node combines outputs from multiple parallel branches into a single context
**Plans**: 3 plans

Plans:
- [x] 02-01-PLAN.md - Parse JSON + Switch nodes with expression evaluation
- [x] 02-02-PLAN.md - Loop node with executor iteration support
- [x] 02-03-PLAN.md - Merge node with executor branch synchronization

### Phase 3: AI Nodes
**Goal**: Users can leverage LLMs for classification and structured data extraction within workflows
**Depends on**: Phase 1
**Requirements**: NODE-05, NODE-06
**Success Criteria** (what must be TRUE):
  1. AI Classify node categorizes input text into user-defined categories using configured LLM
  2. AI Extract node returns structured JSON data extracted from unstructured text
  3. Both nodes use the credential system to authenticate with LLM providers
**Plans**: 3 plans

Plans:
- [x] 03-01-PLAN.md - Add ex_json_schema dependency and LLM utilities module
- [x] 03-02-PLAN.md - AI Classify node processor with confidence scores
- [x] 03-03-PLAN.md - AI Extract node processor with schema validation

### Phase 4: MCP Integration
**Goal**: Users can connect workflows to external tools exposed by MCP servers
**Depends on**: Phase 1
**Requirements**: INTG-01
**Success Criteria** (what must be TRUE):
  1. User can configure an MCP server connection with credentials and transport type
  2. Workflow discovers available tools from connected MCP servers
  3. MCP tool node executes a tool and returns results to workflow context
  4. MCP server timeouts and failures surface as workflow errors (not silent hangs)
**Plans**: 2 plans

Plans:
- [x] 04-01-PLAN.md - MCP infrastructure (hermes_mcp, server schema, connection manager)
- [x] 04-02-PLAN.md - Tool discovery and MCP tool node processor

### Phase 5: Agentic Execution
**Goal**: Users can build workflows where AI agents autonomously decide and execute actions
**Depends on**: Phase 2, Phase 3, Phase 4
**Requirements**: AGNT-01, AGNT-02, AGNT-03, AGNT-04
**Success Criteria** (what must be TRUE):
  1. Multi-turn conversations maintain correct memory across all turns in a session
  2. Agent node autonomously selects and calls tools (HTTP, MCP) based on conversation context
  3. Agent execution respects configurable iteration limits and stops when limits reached
  4. Agent can search past conversation history using semantic similarity
  5. Users can configure cost caps that halt execution when exceeded
**Plans**: 4 plans

Plans:
- [x] 05-01-PLAN.md - pgvector setup and OpenAI embedding provider
- [x] 05-02-PLAN.md - Memory search and token tracking
- [x] 05-03-PLAN.md - Tool registry and agent loop
- [x] 05-04-PLAN.md - Agent node processor integration

### Phase 6: Document Processing
**Goal**: Users can extract text from documents (PDFs, images) for workflow processing
**Depends on**: Phase 1
**Requirements**: NODE-07
**Success Criteria** (what must be TRUE):
  1. Extract Text node converts uploaded PDF documents to text
  2. Extract Text node performs OCR on images to extract text
  3. Extracted text is available in workflow context for downstream nodes
**Plans**: 2 plans

Plans:
- [x] 06-01-PLAN.md - Document processing infrastructure (provider behaviour, LLM Vision provider)
- [x] 06-02-PLAN.md - Extract Text node processor and workflow integration

### Phase 7: Communication Channels
**Goal**: Users can trigger workflows from and send messages through multiple channels
**Depends on**: Phase 1
**Requirements**: INTG-02, INTG-03, INTG-04, INTG-05
**Success Criteria** (what must be TRUE):
  1. HTTP webhooks correctly trigger workflows with request body as input context
  2. Inbound emails trigger workflows with email subject, body, and attachments accessible
  3. Workflows can send messages to Slack channels and receive messages as triggers
  4. Workflows can send SMS messages to configured phone numbers
**Plans**: 5 plans

Plans:
- [x] 07-01-PLAN.md - Infrastructure (dependencies, body reader, signature plug, integration types)
- [x] 07-02-PLAN.md - HTTP webhook fix (INTG-02)
- [x] 07-03-PLAN.md - SMS integration via Twilio (INTG-05)
- [x] 07-04-PLAN.md - Inbound email via SendGrid (INTG-03)
- [x] 07-05-PLAN.md - Slack integration with OAuth (INTG-04)

### Phase 8: User Experience
**Goal**: Users have a polished, intuitive workflow building experience with templates and safety features
**Depends on**: Phase 2, Phase 3, Phase 7
**Requirements**: UX-01, UX-02, UX-03, UX-04
**Success Criteria** (what must be TRUE):
  1. Each node type has configuration UI with dropdowns, templates, and contextual defaults
  2. Users can browse a template library and clone workflows with at least 10 templates available
  3. Users can test workflows with sample data and see results before deploying
  4. Users can view workflow version history and restore any previous version
**Plans**: 6 plans

Plans:
- [x] 08-01-PLAN.md - Infrastructure (dependencies, version/test case schemas)
- [x] 08-02-PLAN.md - Node config templates and grouped sections (UX-01)
- [x] 08-03-PLAN.md - Template library with clone capability (UX-02)
- [x] 08-04-PLAN.md - Workflow testing with dry run support (UX-03)
- [x] 08-05-PLAN.md - Version history with timeline and restore (UX-04)
- [x] 08-06-PLAN.md - Variable picker for node configuration (UX-01)

### Phase 9: Security & Testing
**Goal**: Critical execution paths have comprehensive test coverage ensuring reliability
**Depends on**: Phase 5, Phase 7
**Requirements**: SEC-03, SEC-04
**Success Criteria** (what must be TRUE):
  1. Integration tests cover workflow execution paths including success, failure, and timeout scenarios
  2. Conversation server state machine transitions are validated by unit tests
  3. All tests pass in CI before deployment
**Plans**: 2 plans

Plans:
- [x] 09-01-PLAN.md - Test infrastructure + workflow execution tests (SEC-03)
- [x] 09-02-PLAN.md - Conversation server tests + CI configuration (SEC-04)

## Progress

**Execution Order:**
Phases execute in numeric order: 1 -> 2 -> 3 -> 4 -> 5 -> 6 -> 7 -> 8 -> 9
Note: Phases 2, 3, 4, 6 can run in parallel after Phase 1 (independent work streams).

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. Foundation Hardening | 3/3 | Complete | 2026-01-23 |
| 2. Core Control Nodes | 3/3 | Complete | 2026-01-23 |
| 3. AI Nodes | 3/3 | Complete | 2026-01-23 |
| 4. MCP Integration | 2/2 | Complete | 2026-01-23 |
| 5. Agentic Execution | 4/4 | Complete | 2026-01-23 |
| 6. Document Processing | 2/2 | Complete | 2026-01-23 |
| 7. Communication Channels | 5/5 | Complete | 2026-01-23 |
| 8. User Experience | 6/6 | Complete | 2026-01-23 |
| 9. Security & Testing | 2/2 | Complete | 2026-01-24 |

---
*Roadmap created: 2026-01-22*
*Last updated: 2026-01-24 after Phase 9 completion — MILESTONE COMPLETE*
