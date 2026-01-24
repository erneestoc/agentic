# Phase 9: Security & Testing - Context

**Gathered:** 2026-01-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Comprehensive test coverage for critical execution paths. Integration tests for workflow execution (success, failure, timeout scenarios), unit tests for conversation server state machine transitions, and CI configuration to ensure all tests pass before deployment.

</domain>

<decisions>
## Implementation Decisions

### Test Scope & Priority
- Cover all critical execution paths: end-to-end happy paths, agent loop coverage, and communication channels
- Full branch coverage required — every conditional branch in critical code must have a test
- State machine tests cover every valid transition AND invalid transition rejection
- Tests verify both function outputs AND database state (records created/updated)

### Test Data Strategy
- Mix of factories and fixtures: ExMachina factories for records, JSON fixtures for complex workflow definitions
- Mock all external services: use Mox/Bypass for LLM, MCP, Twilio, Slack, SendGrid
- LLM responses are canned (deterministic) — mocks return fixed JSON for predictable assertions
- Ecto sandbox per test — each test runs in isolated transaction, rolled back after

### Failure Scenarios
- Comprehensive failure coverage: network failures (timeouts, connection refused), data validation failures (invalid JSON, schema mismatches), and resource exhaustion (token limits, iteration caps, cost caps)
- Timeouts: use smart mocking to avoid actual delays — mock immediate timeout errors rather than sleep
- Verify graceful degradation: failures result in proper error states, not crashes
- Assert on error details: tests verify error messages help users understand what went wrong

### CI Requirements
- Maximize test parallelism: async: true where possible
- Fail immediately on flaky tests — no retries, no quarantine
- Full quality checks: mix format --check-formatted, credo, and dialyzer
- Platform: GitHub Actions with Elixir setup action

### Claude's Discretion
- Specific test file organization and naming conventions
- Which test helpers to create
- Dialyzer PLT caching strategy
- Exact GitHub Actions workflow structure

</decisions>

<specifics>
## Specific Ideas

- For timeout simulation, prefer mocking timeout errors directly rather than using Process.sleep (keeps tests fast)
- Tests should verify that graceful degradation works — failures produce proper error states, not process crashes

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 09-security-testing*
*Context gathered: 2026-01-23*
