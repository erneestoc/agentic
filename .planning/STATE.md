# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-01-22)

**Core value:** Non-developers can build flexible, intelligent automation workflows through a visual interface that "just works"
**Current focus:** MILESTONE COMPLETE — v1.0 ready for audit

## Current Position

Phase: 9 of 9 (Security & Testing) — COMPLETE
Plan: 2 of 2 in current phase
Status: Milestone complete
Last activity: 2026-01-24 — Phase 9 verified, all phases complete

Progress: [██████████] 100% (29/29 plans)

## Performance Metrics

**Velocity:**
- Total plans completed: 29
- Average duration: 2.8min
- Total execution time: ~92.5min

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| 01-foundation-hardening | 3 | 9min | 3min |
| 02-core-control-nodes | 3 | 8min | 2.7min |
| 03-ai-nodes | 3 | 5min | 1.7min |
| 04-mcp-integration | 2 | 5min | 2.5min |
| 05-agentic-execution | 4 | 14min | 3.5min |
| 06-document-processing | 2 | 3min | 1.5min |
| 07-communication-channels | 5 | 13min | 2.6min |
| 08-user-experience | 6 | 20.5min | 3.4min |
| 09-security-testing | 2 | 15min | 7.5min |

**Recent Trend:**
- Last 5 plans: 4.5min (08-06), 5min (09-01), 10min (09-02)
- Trend: testing phase slightly longer (expected for comprehensive test creation)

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
- MCP transport types: stdio and http supported
- MCP client naming uses Registry via-tuple for lookup by server ID
- MCP connectivity validation on create/update, with bypass for testing
- Fresh tool discovery (no caching) per MCP CONTEXT.md
- Use Hermes.Client.Base functions with PID for dynamic client lookup
- MCP on_error: continue returns {:ok, %{skipped: true}} pattern
- Use text-embedding-3-small model (1536 dimensions) for embeddings
- HNSW index with vector_cosine_ops for similarity search
- MemorySearch uses 80% similarity threshold by default
- TokenTracker signals cap exceeded at 90% to provide 10% buffer
- AgentLoop checks limits BEFORE each LLM call to prevent overspend
- ToolRegistry dispatches to HTTP/MCP/function/workflow tool types
- Tool results formatted differently for OpenAI vs Anthropic providers
- Agent node result structure: response, status, iterations, tokens map, duration_ms, messages
- Session scope options: isolated (no history), persistent (user sessions), workflow (execution context)
- Semantic history injected as system message with context prefix
- LLM Vision provider supports Anthropic document/image and OpenAI image_url formats
- PDFs supported directly via vision APIs (no conversion needed)
- Document processor output modes: plain_text, by_page, json_schema
- Extract Text node categorized as 'ai' (uses LLM vision APIs)
- credential_id is required for Extract Text node (no development fallback)
- Use Plug.Crypto.secure_compare for timing-safe signature comparisons
- Slack signature validation includes 5-minute timestamp freshness check for replay protection
- CacheBodyReader preserves raw body in conn.assigns[:raw_body] before JSON parsing
- Attachments base64 encoded inline for inbound email (not stored separately)
- Email routing supports exact match, workflow-{id}@domain pattern, and local part wildcard
- Return OK to SendGrid even for unrecognized recipients to prevent retry loops
- HTTP webhook with no webhook_secret configured allows request through (backward compatible)
- Webhook trigger processor returns webhook.body and webhook.received_at for downstream access
- OAuth state uses Phoenix.Token for CSRF protection (10-minute expiry)
- Bot messages ignored to prevent Slack infinite loops
- Slack tokens stored in credential system, team_id in integration.config
- E.164 validation rejects invalid phone numbers before SMS send (no auto-formatting)
- Twilio webhook returns empty TwiML Response (no automatic reply SMS)
- SMS trigger data includes from, to, body, message_sid for downstream access
- WorkflowVersion snapshot stores nodes/edges as JSON map for full restore capability
- Version numbers auto-increment per workflow via max query
- TestCase input_data is required, expected_output optional
- Templates are static maps keyed by node type, loaded via for_node_type/1
- Config groups ordered: basic > model > advanced > error_handling
- Contextual defaults only apply when node.config is empty (nil or %{})
- Template storage as static module attributes (no database)
- Clone generates new UUIDs for all nodes/edges with reference remapping
- Restore creates new version (immutable history, no destructive operations)
- Version history panel mutually exclusive with node config (single right sidebar)
- Node IDs regenerated on restore (avoids ID conflicts, clean graph)
- BFS traversal for upstream node discovery in variable picker
- Variable picker appends to field value (combine with existing text)
- Variable selection messages sent to parent LiveView (not component)
- Separate Executor module for direct workflow execution (testing vs Oban-based production)
- Only external action nodes simulated in dry_run mode (AI nodes execute normally)
- TestPanelComponent uses single update/2 function head with Map.has_key? checks
- Add :adapter option to LLM.chat_with_config for test mocking
- Use Map.has_key? for boolean edge condition evaluation (fixes false value bug)
- GenStateMachine queues calls during internal event processing (not rejected)
- Bypass requires content-type header for JSON auto-parsing in tests

### Pending Todos

None.

### Blockers/Concerns

From research, critical issues to address in Phase 1:
- ~~Credential decryption has silent failures (lib/agentic/credentials.ex:85-92)~~ FIXED in 01-01
- ~~Edge condition evaluation not implemented~~ FIXED in 01-03
- ~~Missing org-scoping audit on database queries~~ FIXED in 01-03 (workflows.ex documented)
- ~~AIPrompt hardcoded to LM Studio~~ FIXED in 01-02

Pre-existing test failures (5) in web controller tests - unrelated to milestone work.

## Session Continuity

Last session: 2026-01-24
Stopped at: MILESTONE COMPLETE — All 9 phases executed and verified
Resume file: None
