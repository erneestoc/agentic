# Phase 1: Foundation Hardening - Context

**Gathered:** 2026-01-22
**Status:** Ready for planning

<domain>
## Phase Boundary

Fix security gaps and complete core execution logic. Users can rely on secure credential handling and correct conditional workflow execution. This phase addresses critical infrastructure issues before building new features.

</domain>

<decisions>
## Implementation Decisions

### Claude's Discretion

This phase has prescriptive success criteria with clear technical requirements:

1. **Credential system** — AIPrompt node retrieves and uses credentials correctly; decryption failures raise visible errors (not silent empty config)
2. **Edge conditions** — Workflows with conditional edges route execution correctly based on edge conditions
3. **Org-scoping** — All database queries return only resources belonging to the user's organization

Claude has full discretion on:
- Error message formatting and logging approach
- Implementation patterns for org-scoping (query interceptors, policy modules, etc.)
- How to surface credential errors to users
- Testing strategy for verifying fixes

</decisions>

<specifics>
## Specific Ideas

No specific requirements — technical approach follows security best practices.

</specifics>

<deferred>
## Deferred Ideas

None — discussion skipped for this infrastructure phase.

</deferred>

---

*Phase: 01-foundation-hardening*
*Context gathered: 2026-01-22*
