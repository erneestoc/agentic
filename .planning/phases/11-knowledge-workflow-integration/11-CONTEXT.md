# Phase 11: Knowledge Workflow Integration - Context

**Gathered:** 2026-01-25
**Status:** Ready for planning

<domain>
## Phase Boundary

Workflows can query knowledge bases with intelligent hybrid search and source attribution. Instead of a standalone "Knowledge Query" node, knowledge bases are attached as tools to the AI Assistant node — the assistant decides when to search based on conversation context. Querying is transparent to end users.

</domain>

<decisions>
## Implementation Decisions

### Knowledge as Assistant Tools
- Knowledge bases are tools the AI assistant can call during conversation — NOT a separate workflow node
- Workflow author attaches knowledge bases to the assistant node (not wired as a separate node in the flow)
- End users never see or know about knowledge bases — interaction feels natural and sentient
- The assistant decides when to search based on conversation context

### Knowledge Base Attachment
- Author can attach multiple knowledge bases to a single assistant
- Dynamic attachment — add/remove knowledge bases from assistant settings without rebuilding the workflow
- New documents are immediately queryable once processing completes (no manual refresh)

### Search Configuration
- Always hybrid search — no mode selector exposed to the author
- Zero configuration for search behavior — opinionated defaults throughout
- Conversation-aware search — system considers recent conversation context to build better search queries, not just latest message
- No result caching — every search is fresh

### Search Quality
- Relevance threshold cutoff — only return results above a minimum score, may return empty if nothing matches
- If knowledge base has no relevant answer, assistant falls back to general knowledge; acknowledges gap only if general knowledge also lacks confidence for domain-specific questions

### Result Handling
- Assistant digests retrieved chunks and synthesizes a natural response — no raw chunk dumping
- No source citation to end users — conversation should feel like talking to someone who knows things
- Source attribution goes into execution log for workflow author debugging (minimal: query + sources used)

### Claude's Discretion
- Number of chunks returned per search (result limit)
- Hybrid search weighting strategy (fixed vs adaptive)
- How conversation context is incorporated into search queries
- Relevance threshold value
- Execution log format and detail level

</decisions>

<specifics>
## Specific Ideas

- "Chat needs to feel sentient" — the assistant should synthesize information naturally, not read from documents
- Knowledge search should be invisible to end users — they're talking to a knowledgeable assistant, not querying a database
- Tool-based architecture — assistant invokes knowledge search as a tool call, like how function calling works in LLMs

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope.

</deferred>

---

*Phase: 11-knowledge-workflow-integration*
*Context gathered: 2026-01-25*
