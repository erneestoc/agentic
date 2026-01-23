# Phase 3: AI Nodes - Context

**Gathered:** 2026-01-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Two LLM-powered node processors: AI Classify (categorize text into user-defined categories) and AI Extract (extract structured data from unstructured text). Both use the credential system for LLM provider authentication. This phase covers the node processors only — agentic tool-calling and conversation memory are Phase 5.

</domain>

<decisions>
## Implementation Decisions

### Classification Behavior
- Categories defined as name with optional description (not required, but available for clarity)
- Configurable single-label vs multi-label per node
- Always return confidence scores (0-1) with each category
- Return "unknown" category when LLM response doesn't match defined categories (not error)

### Extraction Schema
- Use JSON Schema format for defining extraction structure
- Support full nesting (objects within objects, arrays of objects)
- Missing fields return null (not omitted, not error)
- Validate and coerce extracted values — try to convert types ("42" → 42), null if impossible

### LLM Configuration
- Per-node model selection (user chooses which model each AI node uses)
- Fixed instruction prompts — user provides categories/schema, not the LLM instruction layer
- Fixed low temperature for consistent, deterministic results
- Sensible default token limits, but configurable per node if user wants to adjust
- UI tooltips ("i" hovers) to explain technical terms like temperature, tokens

### Error Handling
- Timeout: retry 2-3 times with backoff, then fail
- Malformed LLM output: retry once, then fail
- Rate limits (429): backoff and retry according to API headers
- Include full error details in failure output for debugging

</decisions>

<specifics>
## Specific Ideas

- Configuration UI should have info tooltips explaining LLM terminology (temperature, tokens, etc.) for non-technical users

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 03-ai-nodes*
*Context gathered: 2026-01-23*
