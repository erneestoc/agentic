# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-01-22)

**Core value:** Non-developers can build flexible, intelligent automation workflows through a visual interface that "just works"
**Current focus:** Phase 4 - MCP Integration (Phase 3 complete)

## Current Position

Phase: 4 of 9 (MCP Integration)
Plan: 0 of TBD in current phase
Status: Ready to plan
Last activity: 2026-01-23 — Phase 3 complete, verified

Progress: [████████░░] ~33% (9/27 plans estimated)

## Performance Metrics

**Velocity:**
- Total plans completed: 9
- Average duration: 2.4min
- Total execution time: 22min

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| 01-foundation-hardening | 3 | 9min | 3min |
| 02-core-control-nodes | 3 | 8min | 2.7min |
| 03-ai-nodes | 3 | 5min | 1.7min |

**Recent Trend:**
- Last 5 plans: 3min (02-02), 3min (02-03), 1min (03-01), 2min (03-02), 2min (03-03)
- Trend: stable

*Updated after each plan completion*

## Accumulated Context

### Decisions

Decisions are logged in PROJECT.md Key Decisions table.
Recent decisions affecting current work:

- get_config_value/2 preserves nil return for backwards compatibility
- get_whatsapp_config falls back to integration.config on credential failure
- Fail-open for unknown edge conditions (backward compatibility for custom/future condition types)
- Preserve ID-only getters alongside org-scoped (trusted internal calls don't need re-verification)
- Use get_credential!/1 in AIPrompt (workflow executor validates ownership)
- Development fallback to local LM Studio when no credential_id provided
- ExJSONPath uses [:] syntax for wildcards (not [*])
- Invalid regex patterns return false (not error) for robustness
- Switch no-match returns default: true to continue workflow
- Loop processor signals intent with __loop__ flag, executor handles actual iteration
- Loop variables cleaned up after loop completes to avoid context pollution
- Missing items_field returns empty array (0 iterations) rather than error
- Merge uses shallow merge with last-wins conflict resolution (edge definition order)
- Merge waits for executed branches only, not all defined edges
- fail_on_branch_error defaults to true (fail-fast behavior)
- LLM retry uses :rand.uniform for jitter (BEAM seeded)
- Parse errors retry once only (not exponential backoff)
- AI Classify returns "unknown" category for unrecognized LLM responses (graceful degradation)
- AI Extract missing fields return null (not error or omission)
- Type coercion converts to target type, null on failure (not error)

### Pending Todos

None yet.

### Blockers/Concerns

From research, critical issues to address in Phase 1:
- ~~Credential decryption has silent failures (lib/agentic/credentials.ex:85-92)~~ FIXED in 01-01
- ~~Edge condition evaluation not implemented~~ FIXED in 01-03
- ~~Missing org-scoping audit on database queries~~ FIXED in 01-03 (workflows.ex documented)
- ~~AIPrompt hardcoded to LM Studio~~ FIXED in 01-02

Pre-existing test failures (5) in web controller tests - unrelated to foundation hardening work.

## Session Continuity

Last session: 2026-01-23
Stopped at: Phase 3 complete, ready for Phase 4
Resume file: None
