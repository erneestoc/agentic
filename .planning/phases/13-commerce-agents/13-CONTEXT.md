# Phase 13: Commerce Agents - Context

**Gathered:** 2026-01-26
**Status:** Ready for planning

<domain>
## Phase Boundary

AI agents can conduct commerce conversations: creating payment links during sales conversations, checking order status, qualifying leads with BANT extraction, and structuring lead data from conversation history. This builds on Phase 12's Stripe integration (credential storage, Payment Link creation, webhook handling) by wiring those capabilities into AI agent conversations and adding a new AI Extract node type.

</domain>

<decisions>
## Implementation Decisions

### Payment Link Tool Behavior
- Agent proactively detects purchase intent AND confirms before creating — asks "Would you like me to create a payment link?" before generating
- Payment link presented as URL with summary — agent says something like "Here's your payment link for 2x Widget ($59.98): [url]" with amount breakdown
- Agent can build line items from conversation context OR reference a product catalog if one is configured
- Stripe mode (test/live) inherited from the workflow's `__stripe_mode__` setting — consistent with the standalone node from Phase 12

### Order Status Lookups
- Agent matches users to orders by email — asks for email, looks up Stripe checkout sessions by customer_email
- Order detail level, data source (Stripe API vs local webhook data), and result count are Claude's discretion

### Lead Qualification (BANT)
- Both: a configurable AI Extract node that works in any workflow, PLUS a BANT workflow template that showcases it
- BANT input scope, post-extraction routing/scoring, and template design are Claude's discretion

### AI Extract Node Design
- Configurable LLM credential — just like the AI Assistant node, user picks which LLM to use for extraction
- Input type, schema definition approach (user-friendly field list vs JSON schema), and missing field handling are Claude's discretion
- User expressed preference for "most user friendly" schema configuration

### Claude's Discretion
- Order status: detail level returned, data source (live API vs local), result count per lookup
- BANT: input scope (full transcript vs last N messages), output format (scores vs structured data), template workflow design
- Extract node: input interface, schema definition UX, failure/missing field handling
- Product catalog: whether/how a catalog is stored and referenced (could be a simple JSON config or a database table)

</decisions>

<specifics>
## Specific Ideas

- Payment link tool for AI assistant follows the same pattern as knowledge search tool — dynamically injected based on configuration (established in Phase 11)
- BANT template should showcase the Extract node as a reusable building block, not a one-off
- Extract node schema configuration should be "most user friendly" — lean toward simplicity over power-user features

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope.

</deferred>

---

*Phase: 13-commerce-agents*
*Context gathered: 2026-01-26*
