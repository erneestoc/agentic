# Phase 5: Agentic Execution - Context

**Gathered:** 2026-01-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Implement autonomous AI agent execution within workflows. Agents maintain conversation memory across turns, autonomously select and call tools (HTTP, MCP), respect configurable iteration and cost limits, and can search past conversation history using semantic similarity. This phase builds the agent loop infrastructure and a workflow node for agent execution.

</domain>

<decisions>
## Implementation Decisions

### Conversation memory
- Store each message as database row (persistent, queryable, survives restarts)
- Session scope configurable per-node: isolated per-run vs. persistent per-user
- System prompts: depends on node type — some nodes fully customizable, others have fixed prompts

### Tool selection
- User explicitly configures which tools (HTTP, MCP, etc.) the agent can use — not all tools by default
- Fully autonomous execution — no user confirmation required for tool calls
- Tool errors feed back to agent for retry or alternative approach
- Support parallel tool calls if LLM requests multiple simultaneously

### Execution limits
- Iteration limit configurable with default of 10 turns
- Cost tracking via token count (input + output tokens per execution)
- When limit reached: complete current LLM turn, then stop before next iteration

### History search
- Configurable embedding provider via credential system (OpenAI, etc.)
- Primary storage: pgvector in Postgres, scoped by user and/or workflow
- Optional: support AWS managed vector stores (OpenSearch Serverless, etc.)
- Relevant history automatically injected into context (not an explicit tool)

### Claude's Discretion
- Context window pruning strategy (sliding window vs. summarization)
- Org-level default limits implementation
- Which content to embed (full messages vs. messages + tool results vs. summaries)

</decisions>

<specifics>
## Specific Ideas

- pgvector scoping should support per-user and per-workflow isolation
- Consider sentence-transformers as a local embedding option alongside remote providers
- AWS managed vector stores as an enterprise option

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 05-agentic-execution*
*Context gathered: 2026-01-23*
