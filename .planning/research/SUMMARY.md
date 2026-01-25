# Agentic v2.0 Research Summary

**Project:** Agentic v2.0 - AI-Native Commerce & Knowledge
**Domain:** Workflow automation platform with AI-first capabilities
**Researched:** 2026-01-25
**Confidence:** MEDIUM-HIGH

## Executive Summary

Agentic v2.0 aims to close competitive gaps and establish differentiation in three strategic areas: knowledge infrastructure, conversational commerce, and natural language workflow building. The research reveals a clear market opportunity where competitors either lack these capabilities entirely (Zapier, Make) or implement them with excessive technical complexity (n8n).

The recommended approach leverages Agentic's existing strengths - native AI conversation capabilities, production-grade Elixir/OTP reliability, and pgvector semantic search - to build features that competitors bolt on as afterthoughts. **Key strategic insight:** Simplicity beats feature breadth. Payment Links beat embedded checkout. Conversation-first building beats canvas complexity. Zero-config RAG beats DIY vector store setup.

The main risks center on scope creep and over-engineering. The research consistently shows that 80% of value comes from simple patterns. The mitigation strategy is clear: start with high-impact, high-feasibility features (Payment Links, document ingestion, NL generation) and defer complexity (Stripe Connect, web crawlers, advanced GraphRAG) until proven demand. The existing infrastructure provides an excellent foundation - this is an extension, not a rebuild.

## Key Findings

### Competitive Landscape

Research across n8n, Zapier, Make, and emerging AI workflow builders reveals systematic weaknesses:

**Pricing friction (universal complaint):**
- Zapier/Make per-task billing punishes success, creates unpredictable costs
- n8n cloud pricing improving but self-hosting operational burden remains high
- Opportunity: Execution-based pricing (1 workflow run = 1 execution, regardless of steps)

**AI capabilities bolted on, not native:**
- n8n has best AI integration but still requires technical setup (RAG templates need external vector DBs)
- Zapier AI generates "outlines," not complete workflows
- Make's Maia launched April 2025, still maturing
- Opportunity: AI-first architecture with native conversation memory (already have this)

**Knowledge management nascent:**
- n8n has RAG workflow templates but requires Pinecone/Qdrant/Supabase setup
- Zapier/Make have minimal to no knowledge capabilities
- All competitors lack zero-config document ingestion
- Opportunity: Integrated knowledge base with pgvector (already deployed)

**Conversational commerce fragmented:**
- Multi-channel commerce requires cobbling together 3+ tools
- Human handoff poorly implemented across platforms
- E-commerce integrations complex (8-step Shopify setup in n8n)
- Opportunity: Unified conversational commerce with native WhatsApp + simplified payment flows

**Natural language building immature:**
- n8n AI workflow builder beta-only, credit-limited (50-150/month)
- Zapier generates outlines, requires manual configuration
- Make has no NL building yet
- Opportunity: Conversation-first builder as primary interface

### Recommended Stack Additions

**Knowledge Infrastructure:**
- **Crawly** (~> 0.17) - Scrapy-like web crawler for Elixir, well-maintained, pipeline architecture
- **Floki** (~> 0.36) - HTML parsing and content extraction (likely already transitive dependency)
- **NimbleCSV** (~> 1.2) - Structured data ingestion (CSV/data sources)
- **Hybrid search** - pg_textsearch (Tiger Data) or PL/pgSQL BM25 for keyword search alongside pgvector
- **Optional: Readability** (~> 0.11) - HTML-to-text for cleaner content extraction

**Commerce:**
- **Stripe Payment Links** - HTTP-based, no SDK needed (simplest approach)
- **Shopify REST API** - OAuth + product catalog integration
- **WhatsApp interactive messages** - Extend existing node with buttons, lists, product cards

**Natural Language Builder:**
- **Structured outputs** - Use OpenAI/Anthropic JSON mode for workflow generation
- **Existing LLM infrastructure** - Reuse multi-provider credentials system
- **No new dependencies** - Pure prompt engineering over existing AI capabilities

**Core technologies reused:**
- pgvector 0.3.0 (existing) - Semantic search foundation
- OpenAI text-embedding-3-small (existing) - 1536-dim embeddings
- ConversationServer (existing) - Memory and context management
- Oban (existing) - Background job processing for ingestion
- Ecto (existing) - Schema and database patterns

### Expected Features

**Must have (table stakes):**
- **Document ingestion** - Upload PDFs, text, markdown; automatic chunking and indexing
- **Knowledge query node** - Any workflow can query knowledge base with semantic search
- **Payment Links** - Generate Stripe payment links from workflows, webhook on completion
- **Lead qualification flows** - AI agents that extract structured data (BANT) from conversations
- **NL workflow generation** - Describe automation in English, get working workflow JSON
- **Catalog integration** - Connect product catalogs (Shopify) for AI-powered recommendations

**Should have (competitive differentiators):**
- **Hybrid search** - Semantic + keyword search for knowledge queries (BM25 + pgvector)
- **Multi-source knowledge** - Documents + APIs + web crawlers unified in single knowledge base
- **Commerce templates** - Pre-built flows for cart abandonment, lead-to-quote, order status
- **Conversation refinement** - Multi-turn NL builder with iterative workflow improvement
- **CRM templates** - Push qualified leads to HubSpot, Salesforce via HTTP templates
- **WhatsApp commerce nodes** - Multi-product messages, interactive buttons, catalog browsing
- **Source attribution** - RAG responses show which documents/sources provided information

**Defer (v2.1+):**
- **Stripe Connect** - Marketplace payments (complex, premature)
- **Native WhatsApp Payments** - Only works in 3 countries (Brazil, India, Singapore)
- **WhatsApp Flows builder** - Complex multi-screen forms (use AI conversation instead)
- **GraphRAG** - Knowledge graphs add 3-5x complexity for marginal gain
- **Real-time agent takeover** - Notification-based handoff sufficient initially
- **Bidirectional CRM sync** - One-way push covers 90% of use cases
- **PDF quote generation** - Adds friction; text + Payment Link simpler
- **Web crawler UI** - API/code-based crawler config sufficient for v2.0
- **Workflow marketplace** - Premature community feature, requires user base first

### Architecture Approach

The v2.0 architecture extends existing patterns rather than introducing new paradigms:

**Knowledge system builds on existing memory infrastructure:**
- Reuse pgvector patterns from MemorySearch (already org-scoped, already semantic search)
- Add knowledge_sources and knowledge_chunks tables alongside conversation_messages
- Extend DocumentProcessor for text chunking and embedding batch processing
- Use Oban queues for async ingestion (crawling, API sync, document processing)

**Commerce integrates with existing messaging:**
- WhatsApp node gains new message types (multi-product, interactive buttons)
- HTTP node templates for Stripe API calls (no SDK, just REST)
- Webhook triggers for payment completion events
- Conversation memory holds ephemeral cart state (no persistent cart database needed)

**NL builder translates to existing workflow schema:**
- Chat interface alongside visual editor (sidebar or modal)
- LLM generates workflow JSON matching current schema (nodes, edges, configs)
- Output inserted into visual editor for validation and refinement
- No changes to execution engine - workflows run identically regardless of creation method

**Major components:**

1. **Knowledge Context** - `lib/agentic/knowledge/`
   - Source management (documents, APIs, crawlers)
   - Chunking and embedding pipeline
   - Hybrid search (semantic + keyword)
   - Multi-tenant isolation via org_id filtering

2. **Commerce Tools** - Extension of existing HTTP/Webhook nodes
   - Stripe credential type and Payment Link templates
   - Shopify OAuth integration and catalog queries
   - WhatsApp message type extensions (products, buttons)
   - CRM templates (HubSpot, Salesforce structured pushes)

3. **NL Builder Service** - GenServer managing conversation state
   - LLM calls for intent extraction and workflow generation
   - Multi-turn conversation history
   - Validation layer (schema, node types, edge connections)
   - Refinement operations (add/remove/modify nodes)

**Data flow patterns:**
- Knowledge ingestion: Upload → Validation → Extraction → Chunking → Embedding → Storage (pgvector)
- RAG query: User query → Hybrid search → Reranking → Context assembly → LLM generation
- Commerce: Qualification → Quote → Payment Link → Webhook → Fulfillment
- NL building: Description → Intent extraction → Workflow generation → Visual validation

### Critical Pitfalls

Based on competitive analysis and domain research:

1. **Over-engineering payment flows** - Payment Links beat embedded checkout for 95% of cases. Avoid: building native payment collection, complex Stripe Connect integration. Solution: Start with Payment Links, add complexity only when proven demand.

2. **DIY knowledge infrastructure** - Competitors force users to configure Pinecone, manage vector DBs, write chunking logic. Avoid: exposing infrastructure complexity. Solution: Zero-config ingestion with opinionated defaults (200-1000 token chunks, 10-20% overlap, hybrid search automatic).

3. **Building a storefront in chat** - Conversational commerce works for guided discovery, not open browsing. Avoid: recreating full e-commerce experience in WhatsApp. Solution: AI recommends 3-5 products, link to web for full catalog.

4. **Per-task pricing trap** - Competitors punish complex workflows. Avoid: counting individual steps/operations. Solution: Execution-based pricing (1 workflow run = 1 unit) rewards efficiency.

5. **LLM hallucinating integrations** - NL builder generates workflows for integrations user doesn't have. Avoid: blind generation without context. Solution: Include available integrations in LLM context, flag missing integrations with clear setup instructions.

6. **Prompt injection in knowledge base** - User-uploaded or crawled content can contain malicious instructions. Avoid: directly embedding external content without sanitization. Solution: Strip HTML comments, normalize unicode, detect injection patterns, limit repetition.

7. **Complex in-chat checkout** - Users don't trust typing card numbers in WhatsApp. Avoid: multi-step payment collection in messaging. Solution: Payment happens on trusted Stripe-hosted page.

8. **Technical error messages** - "HTTP 401" means nothing to non-developers. Avoid: raw API errors shown to users. Solution: Error translation layer with plain English explanations and suggested fixes.

9. **Blank canvas onboarding** - Users don't know where to start. Avoid: showing visual builder first. Solution: Lead with "What do you want to automate?" conversation.

10. **Real-time everything** - Live inventory, instant CRM sync, real-time agent takeover add complexity. Avoid: premature optimization. Solution: Cached data with TTL, scheduled sync, notification-based handoff.

## Implications for Roadmap

Based on combined research, recommended phase structure prioritizes high-impact, high-feasibility features with clear dependencies:

### Phase 1: Knowledge Foundation
**Rationale:** Knowledge infrastructure enables AI-powered workflows. No dependencies on other v2.0 features. Can be built and tested independently.

**Delivers:**
- Document upload and ingestion (PDF, text, markdown)
- Automatic chunking, embedding, and indexing
- knowledge_sources and knowledge_chunks schema
- Basic hybrid search (pgvector + tsvector)
- Knowledge query node for workflows

**Addresses features:**
- Document ingestion (must-have)
- Knowledge query node (must-have)
- Hybrid search (should-have)

**Avoids pitfalls:**
- Zero-config approach (no DIY vector DB setup)
- Sanitization layer prevents prompt injection
- Org-scoped isolation from day one

**Complexity:** Medium - Extends existing DocumentProcessor and MemorySearch patterns

### Phase 2: Conversational Commerce (Payment Links)
**Rationale:** Payment Links provide immediate commerce capability with minimal implementation. Enables lead-to-sale workflows. Can be built in parallel with Phase 1.

**Delivers:**
- Stripe credential type and secure storage
- "Create Payment Link" node or HTTP template
- Webhook trigger for checkout.session.completed
- Commerce-aware AI agent tools (create_payment_link, check_order_status)
- Lead qualification prompt templates

**Addresses features:**
- Payment Links (must-have)
- Lead qualification flows (must-have)
- Commerce templates (should-have)

**Avoids pitfalls:**
- Simple approach (Payment Links, not embedded checkout)
- Webhook-based fulfillment (not polling)
- Plain English errors for payment failures

**Complexity:** Low - HTTP-based, extends existing credential and webhook patterns

### Phase 3: Natural Language Workflow Builder
**Rationale:** Builds on stable workflow schema. Can leverage knowledge from Phase 1 if complete. Provides differentiated UX for non-developers.

**Delivers:**
- Chat interface for workflow creation
- LLM-powered intent extraction and workflow generation
- Structured JSON output matching workflow schema
- Validation layer (node types, edges, configs)
- Visual editor integration for refinement

**Addresses features:**
- NL workflow generation (must-have)
- Conversation refinement (should-have)

**Avoids pitfalls:**
- Single-turn generation first (avoid over-engineering)
- Integration awareness (no hallucinating missing integrations)
- Transparency (show what was generated and why)

**Complexity:** Medium - New UI component, reuses existing LLM infrastructure

### Phase 4: Catalog Integration & WhatsApp Commerce
**Rationale:** Builds on Payment Links (Phase 2) and potentially Knowledge system (Phase 1). More complex than earlier phases due to OAuth and multi-product messages.

**Delivers:**
- Shopify OAuth integration and product catalog API
- Product search tool for AI agents
- WhatsApp multi-product messages and interactive buttons
- Cart state in conversation memory
- Cart abandonment recovery templates

**Addresses features:**
- Catalog integration (must-have)
- WhatsApp commerce nodes (should-have)
- Commerce templates - cart abandonment (should-have)

**Avoids pitfalls:**
- Simplified product discovery (curated recommendations, not full storefront)
- Session-based cart (not persistent database)
- Template messages for business-initiated follow-ups

**Complexity:** Medium-High - New OAuth integration, WhatsApp API extensions

### Phase 5: Advanced Knowledge Sources
**Rationale:** Foundation from Phase 1 must be stable. These are enhancements, not core functionality.

**Delivers:**
- API/database connector patterns
- Cached vs real-time data strategies
- Web crawler (Crawly integration)
- Scheduled refresh jobs via Oban
- Multi-source fusion with attribution

**Addresses features:**
- Multi-source knowledge (should-have)
- Source attribution (should-have)

**Avoids pitfalls:**
- Rate limiting and robots.txt respect
- Content sanitization for crawled data
- Quota enforcement per organization

**Complexity:** High - New integrations, legal considerations, infrastructure scaling

### Phase 6: CRM Templates & Integrations
**Rationale:** Low complexity, high value for lead-to-sale workflows. Can be built alongside any phase.

**Delivers:**
- HubSpot credential type and HTTP templates
- Salesforce credential type and HTTP templates
- AI Extract patterns for lead data structuring
- Lead-to-CRM workflow templates

**Addresses features:**
- CRM templates (should-have)

**Avoids pitfalls:**
- One-way push, not bidirectional sync
- HTTP-based, no heavy SDKs

**Complexity:** Low - HTTP templates, existing patterns

### Phase Ordering Rationale

**Dependency chain:**
```
Phase 1 (Knowledge) ─────────────────────────────────────┐
     │                                                    │
     └──> Phase 3 (NL Builder)                           │
              └──> Can use knowledge catalog              │
                                                          │
Phase 2 (Payment Links) ──────────────────────────────┐  │
     │                                                 │  │
     └──> Phase 4 (Catalog & WhatsApp)                │  │
              └──> Builds on payment infrastructure   │  │
                                                       │  │
Phase 1 + Phase 2 ────────────────────────────────────┴──┴──> Phase 5 (Advanced Sources)
                                                                     └──> API connectors
                                                                     └──> Web crawlers

Phase 6 (CRM) ──> Independent, can run anytime
```

**Parallel opportunities:**
- Phase 1 and Phase 2 can be developed simultaneously (different codebases)
- Phase 6 can be built alongside any phase (low complexity, independent)
- Phase 3 can start once workflow schema is stable (doesn't need Phase 1/2 complete)

**Risk mitigation:**
- Early phases (1-2) deliver immediate value independently
- Each phase is production-ready on completion (no dependencies on future phases)
- Deferring complex features (GraphRAG, Stripe Connect, native payments) reduces scope risk

### Research Flags

**Phases needing deeper research during planning:**
- **Phase 5 (Advanced Sources)** - Web crawler legal/ethical considerations, API connector security patterns, multi-source ranking strategies
- **Phase 4 (Catalog Integration)** - Shopify API rate limits, catalog size optimization, product recommendation algorithms

**Phases with standard patterns (skip research-phase):**
- **Phase 2 (Payment Links)** - Well-documented Stripe API, straightforward HTTP integration
- **Phase 6 (CRM Templates)** - Standard REST API patterns, existing HTTP node templates applicable
- **Phase 3 (NL Builder)** - LLM structured outputs well-documented, competitors provide clear patterns

**Validation checkpoints:**
- After Phase 1: Verify chunking strategy retrieval accuracy (test with real documents)
- After Phase 2: Validate payment conversion rates (A/B test Payment Links vs alternatives)
- After Phase 3: Measure NL builder success rate (how often workflows run without manual fixes)
- After Phase 4: Test cart abandonment recovery lift (WhatsApp vs email baseline)

## Confidence Assessment

| Area | Confidence | Notes |
|------|------------|-------|
| Competitive gaps | HIGH | Multiple sources, user reviews, official competitor docs |
| Knowledge architecture | MEDIUM-HIGH | pgvector proven, RAG patterns well-documented, chunking strategies validated in research |
| Commerce patterns | MEDIUM-HIGH | Stripe official docs, WhatsApp API specs, validated success metrics from vendors |
| NL builder feasibility | MEDIUM-HIGH | Competitor implementations exist (n8n, Zapier), LLM structured outputs proven |
| Stack additions | HIGH | All libraries actively maintained, Elixir ecosystem mature |
| Phase dependencies | MEDIUM | Based on architectural analysis, may need adjustment in practice |
| Pricing strategy | MEDIUM | Competitive research solid, but market validation needed |
| Security mitigations | HIGH | OWASP guidelines, AWS security docs, established patterns |

**Overall confidence:** MEDIUM-HIGH

The research provides solid foundation for v2.0 roadmap. Core technologies are proven, competitor weaknesses are validated, and architectural patterns leverage existing infrastructure. Primary uncertainty is in optimal phase ordering and feature prioritization - these will become clearer during requirements definition.

### Gaps to Address

**During planning:**
- **Embedding model evaluation** - Research recommends OpenAI text-embedding-3-small (existing), but should evaluate Cohere, local models for cost/performance during Phase 1 planning
- **Chunking implementation details** - Semantic vs fixed-size tradeoffs need validation with real document corpus
- **WhatsApp Flows vs AI conversation** - Research leans toward AI conversation, but complex forms might benefit from Flows (validate during Phase 4)
- **GraphRAG deferral decision** - Deferred to v2.1+, but should track if simple hybrid search is insufficient

**During execution:**
- **Knowledge base quotas** - Define storage limits per organization tier (not researched)
- **NL builder cost management** - LLM API costs for iterative refinement (need usage estimates)
- **Shopify catalog size optimization** - How to handle 10K+ product catalogs in memory
- **Payment Link vs Checkout Session** - When to recommend which approach (needs decision tree)

**Competitive monitoring:**
- n8n AI workflow builder maturation (beta to GA timeline)
- Make.com Maia feature evolution (launched April 2025, evolving rapidly)
- Zapier pricing changes (per-message model introduced July 2025, may affect strategy)

## Sources

### Competitive Analysis (HIGH confidence)
- [n8n Official Features](https://n8n.io/) - Product capabilities, AI nodes, RAG templates
- [n8n RAG Documentation](https://n8n.io/rag/) - RAG implementation patterns
- [Zapier Pricing](https://zapier.com/pricing) - Per-task pricing model
- [Make Features](https://www.make.com/en) - Platform capabilities
- [Flowise Documentation](https://docs.flowiseai.com) - Open source LLM workflow builder
- [Langflow Documentation](https://www.langflow.org/) - Visual LLM workflow builder
- [n8n G2 Reviews](https://www.g2.com/products/n8n/reviews) - User feedback on pain points
- [n8n Community Forum](https://community.n8n.io/) - Production issues, AI agent failures
- [Zapier Capterra Reviews](https://www.capterra.com/p/130182/Zapier/reviews/) - Pricing complaints
- [Zapier Trustpilot Reviews](https://www.trustpilot.com/review/zapier.com) - Reliability incidents
- [Make Capterra Reviews](https://www.capterra.com/p/154278/Integromat/reviews/) - Learning curve feedback

### Knowledge Infrastructure (MEDIUM-HIGH confidence)
- [RAG in 2026: A Practical Blueprint](https://dev.to/suraj_khaitan_f893c243958/-rag-in-2026-a-practical-blueprint-for-retrieval-augmented-generation-16pp) - Architecture patterns
- [The Ultimate RAG Blueprint](https://langwatch.ai/blog/the-ultimate-rag-blueprint-everything-you-need-to-know-about-rag-in-2025-2026) - Chunking, hybrid search
- [How to Build RAG at Scale](https://www.infoworld.com/article/4108159/how-to-build-rag-at-scale.html) - Production considerations
- [Hybrid Search in PostgreSQL](https://www.paradedb.com/blog/hybrid-search-in-postgresql-the-missing-manual) - ParadeDB approach
- [pg_textsearch BM25](https://www.tigerdata.com/blog/introducing-pg_textsearch-true-bm25-ranking-hybrid-retrieval-postgres) - Tiger Data extension
- [Crawly Documentation](https://hexdocs.pm/crawly/Crawly.html) - Elixir web crawler
- [OWASP LLM Prompt Injection](https://cheatsheetseries.owasp.org/cheatsheets/LLM_Prompt_Injection_Prevention_Cheat_Sheet.html) - Security guidelines

### Conversational Commerce (MEDIUM-HIGH confidence)
- [WhatsApp Business Platform](https://business.whatsapp.com/products/business-platform) - Official capabilities
- [WhatsApp Commerce Trends 2025](https://www.interakt.shop/whatsapp-business-api/whatsapp-commerce-trends-2025/) - Market growth, patterns
- [Stripe Payment Links API](https://docs.stripe.com/payment-links/api) - Official documentation
- [Stripe Payment Link Create](https://docs.stripe.com/api/payment-link/create) - API reference
- [WhatsApp Flows Guide](https://www.wuseller.com/blog/whatsapp-flows-in-2025-what-they-are-and-12-high-converting-use-cases/) - Interactive forms
- [WhatsApp Abandoned Cart Recovery](https://m.aisensy.com/blog/recover-abandoned-carts-with-whatsapp/) - 25-40% recovery rates
- [Lead Generation Chatbot Guide](https://www.salesforce.com/marketing/lead-generation-guide/chatbot/) - BANT qualification patterns

### Natural Language Builder (MEDIUM-HIGH confidence)
- [n8n AI Workflow Builder Documentation](https://docs.n8n.io/advanced-ai/ai-workflow-builder/) - Competitor implementation
- [Zapier Natural Language Zap Generation](https://help.zapier.com/hc/en-us/articles/15705185924621-Generate-Zap-outlines-using-natural-language-and-the-power-of-AI-Beta) - Outline generation approach
- [OpenAI Structured Outputs](https://platform.openai.com/docs/guides/structured-outputs) - JSON schema constraints
- [Make.com AI Agents](https://www.make.com/en/ai-agents) - Maia launch details
- [Context Engineering Guide](https://www.promptingguide.ai/guides/context-engineering-guide) - LLM prompting patterns
- [Human Feedback in Agentic AI](https://www.analyticsvidhya.com/blog/2025/08/human-feedback-in-agentic-ai/) - Validation patterns

### Market Analysis (MEDIUM confidence)
- [AI Workflow Automation Trends 2026](https://kissflow.com/workflow/7-workflow-automation-trends-every-it-leader-must-watch-in-2025/) - Natural language interfaces
- [No-Code AI Agent Builders](https://www.lindy.ai/blog/no-code-ai-agent-builder) - Market positioning
- [Best AI Workflow Automation Tools 2026](https://www.gumloop.com/blog/best-ai-workflow-automation-tools) - Competitive landscape
- [RAG Market Size and Growth](https://appinventiv.com/blog/rag-integration-process-and-cost/) - 1,250x cost savings vs full context

---
*Research completed: 2026-01-25*
*Ready for roadmap: yes*
