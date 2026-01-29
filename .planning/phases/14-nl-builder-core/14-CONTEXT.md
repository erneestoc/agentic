# Phase 14: NL Builder Core - Context

**Gathered:** 2026-01-28
**Status:** Ready for planning

<domain>
## Phase Boundary

Users can create workflows by describing them in natural language in a chat interface. The system generates valid workflow JSON and displays it in the visual editor for validation. Users can continue modifying workflows via chat from the editor.

</domain>

<decisions>
## Implementation Decisions

### Chat Interface
- New top-level `/create` page for initial workflow creation
- Simple text input (no visible toolbar) — tools appear contextually
- AI-triggered configuration tools: when AI needs a credential/model selection, it renders the selector inline in the chat
- Welcome message on first visit: AI greets and prompts what user wants to build
- After workflow creation, conversation continues from workflow editor via slide-out chat panel

### Generation Feedback
- Final reveal approach: chat-only during conversation, "View Workflow" shows result
- Streaming output with step-by-step narration: show "Building workflow..." with progress updates as AI constructs
- Clarification approach: Claude's discretion — AI picks reasonable defaults and mentions them, user can correct
- Error handling: context-dependent combination of inline error messages, toast notifications, and partial results with gaps highlighted

### Output Handling
- After generation: navigate directly to workflow editor with chat panel open for continued iteration
- Offer testing guidance: suggest how to test the workflow or provide example inputs
- Slide-out panel for chat in editor (right side)
- If user requests completely different workflow from editor chat: ask whether to replace current or create new workflow
- Chat history linked to workflow: persisted and visible when reopening editor chat
- When creating new workflow from existing conversation: copy relevant nodes to new workflow

### LLM Strategy
- Use user's configured LLM model (not hardcoded)
- Tool-based discovery: AI calls tools like `list_node_types()`, `list_credentials()` to discover available capabilities
- Plan-then-execute pattern: generate plan first, confirm with user, then construct workflow
- Full agent toolkit: workflow manipulation + discovery + search_knowledge + API calls for testing

### Dogfooding Principle
- **Build the NL Builder using Agentic workflows themselves**
- Create necessary infrastructure: streaming capability, APIs, tools — whatever is needed
- Keep generic features generic, build specifics for this use case
- Consider building private MCP server if it simplifies the architecture

### Context Management
- Research modern builder patterns (Claude Bots/Moltbot, similar tools)
- Implement context compacting for long conversations
- Maintain plain-text workflow summary as knowledge document
- Follow prompt security best practices (prevent injection)

### Claude's Discretion
- Exact welcome message wording
- How to present plan for user confirmation
- Tool call sequencing and optimization
- Context window management strategy

</decisions>

<specifics>
## Specific Ideas

- "We should use a workflow built with this same tool to create the natural language tool to build the workflows" — dogfooding is core to the approach
- Tools should include boxes with separate input fields for secrets, dropdowns for model selection, input forms for data — all configurable inline in chat
- Make very obvious that secrets are stored securely and shared as reference to AI, not fed as plaintext
- Chat should offer to test workflows or give examples of how to test integrations

</specifics>

<deferred>
## Deferred Ideas

- Clarifying questions with option buttons (Phase 15: NL Builder Intelligence)
- Multi-turn refinement like "add error handling" (Phase 15: NL Builder Intelligence)
- Showing available integrations and suggestions (Phase 16: NL Builder Polish)
- Explaining what was generated and why (Phase 16: NL Builder Polish)
- Workflow validation before presenting (Phase 16: NL Builder Polish)

</deferred>

---

*Phase: 14-nl-builder-core*
*Context gathered: 2026-01-28*
