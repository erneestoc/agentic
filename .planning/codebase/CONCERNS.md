# Codebase Concerns

**Analysis Date:** 2026-01-22

## Tech Debt

**Hardcoded LLM Configuration in AIPrompt Processor:**
- Issue: `lib/agentic/executions/node_processors/ai_prompt.ex` contains hardcoded LM Studio configuration instead of using credentials system
- Files: `lib/agentic/executions/node_processors/ai_prompt.ex` (lines 28-30)
- Impact: Cannot switch between LLM providers; will fail if LM Studio not running at localhost:1234; inconsistent with how agents handle LLM configuration
- Fix approach: Refactor to use agent-based credential system or allow dynamic provider selection through node config

**Incomplete WhatsApp Integration Handler:**
- Issue: Generic HTTP webhook handler in webhook controller has placeholder implementation
- Files: `lib/agentic_web/controllers/webhook_controller.ex` (lines 86-94)
- Impact: HTTP webhooks don't trigger workflows; partial implementation blocking webhook functionality
- Fix approach: Implement workflow triggering logic for generic HTTP webhooks based on trigger configuration

**Duplicate Import in WorkflowExecutor:**
- Issue: `Agentic.Executions` imported twice on lines 9-10
- Files: `lib/agentic/workers/workflow_executor.ex` (lines 9-10)
- Impact: Code smell; potential confusion when maintaining; no functional impact
- Fix approach: Remove duplicate import

**Node Types Configuration Inconsistency:**
- Issue: Node configuration uses string keys in some places and atom keys in others (inconsistent access patterns)
- Files: `lib/agentic/executions/node_processors/http_request.ex` (lines 14-17), `lib/agentic/executions/node_processors/ai_prompt.ex` (lines 17-19)
- Impact: Runtime errors if config format inconsistent; defensive coding required in every processor
- Fix approach: Standardize config format to always use string keys or always atoms through a normalization layer

## Security Considerations

**Credential Decryption Error Handling Too Permissive:**
- Risk: Failed decryption silently returns empty config instead of raising error
- Files: `lib/agentic/credentials.ex` (lines 85-92)
- Current mitigation: Config values fallback to nil if key not found
- Recommendations: Log failed decryption attempts; distinguish between "no credential" and "decryption failed"; alert on repeated failures

**LLM API Key Exposure in Logs:**
- Risk: Error logging in LLM adapters includes full response bodies which may contain sensitive data
- Files: `lib/agentic/llm/openai_compatible.ex` (lines 29-30), `lib/agentic/executions/node_processors/http_request.ex` (lines 47-48)
- Current mitigation: Logger.error used (production vs dev config dependent)
- Recommendations: Redact sensitive data from logs; use structured logging with sanitization; never log full request/response bodies

**Template Variable Injection in HTTP Requests:**
- Risk: HTTP request headers and URLs are templated with context values using simple string replacement
- Files: `lib/agentic/executions/node_processors/http_request.ex` (lines 14-22, 56-60)
- Current mitigation: Basic regex pattern matching on variable names
- Recommendations: Validate URL structure before sending; implement URL parsing to prevent injection; sanitize all context values before substitution

**Webhook Token Lookup Without Rate Limiting:**
- Risk: Webhook endpoints attempt to find integration by token without any rate limiting or attempt tracking
- Files: `lib/agentic_web/controllers/webhook_controller.ex` (lines 15-24, 50-59)
- Current mitigation: None - direct database lookup on every request
- Recommendations: Implement rate limiting per IP; add CAPTCHA after failed attempts; use constant-time token comparison

**SQL Injection in Dynamic Queries:**
- Risk: While using parameterized queries, dynamic filter functions accept raw values that could be misused
- Files: `lib/agentic/executions.ex` (lines 21-22, 28-32), `lib/agentic/conversations.ex` (lines 21-32)
- Current mitigation: Ecto's parameterized queries provide protection
- Recommendations: Enforce whitelist validation on status/status enums; add type checking before query execution

**Credential Storage Without IV:**
- Risk: Encrypted credential config uses `cloak_ecto` but IV handling unclear
- Files: `lib/agentic/credentials.ex` (entire module for encryption)
- Current mitigation: Using `cloak_ecto` library which should handle IV
- Recommendations: Audit encryption configuration; verify IV is truly random per credential; test decryption after rotation

## Performance Bottlenecks

**No Database Indexes on Frequently Queried Fields:**
- Problem: Execution context and result stored as unindexed JSON fields
- Files: `priv/repo/migrations/20260122011426_create_executions.exs` (lines 13-14, 35)
- Cause: JSON queries cannot use indexes; large execution contexts will slow down queries
- Improvement path: Create functional indexes on JSON fields for status filtering; consider decomposing context into separate columns for frequently accessed values

**Workflow Graph Traversal Inefficiency:**
- Problem: Adjacency list rebuilt in memory for every workflow execution; edges not optimized for lookup
- Files: `lib/agentic/workers/workflow_executor.ex` (lines 76-79)
- Cause: O(n) edge iteration for each node execution; recursive traversal can cause stack issues on large graphs
- Improvement path: Preload and cache adjacency data; use topological sort once instead of dynamic traversal; implement iterative execution instead of recursive

**N+1 Query in Workflow Builder:**
- Problem: Node types by category loaded on every page load without caching
- Files: `lib/agentic_web/live/workflow_live/builder.ex` (lines 21-27)
- Cause: Static data computed fresh every time; no memoization
- Improvement path: Cache node type definitions in memory; invalidate only when NodeTypes module changes; use ETS for process-local caching

**Conversation Server Idle Timeout Memory Leak:**
- Problem: Conversation servers timeout after 30 minutes but accumulate if never accessed
- Files: `lib/agentic/conversations/conversation_server.ex` (line 16, lines 71-90)
- Cause: Registry-based process registry without cleanup for abandoned conversations
- Improvement path: Implement periodic cleanup task; add supervisor that monitors inactive conversations; track last heartbeat vs idle timer

**No Pagination Defaults:**
- Problem: Some list queries have defaults (50 records) but some don't
- Files: `lib/agentic/executions.ex` (line 24), `lib/agentic/conversations.ex` (line 24)
- Cause: Inconsistent defaults across contexts
- Improvement path: Establish global default limit; add hard cap to prevent runaway queries; implement cursor-based pagination

## Fragile Areas

**Workflow Execution Graph Logic:**
- Files: `lib/agentic/workers/workflow_executor.ex` (entire module, ~200 lines)
- Why fragile: Complex recursive node traversal with conditional edge routing; edge cases in loop and conditional logic not fully tested
- Safe modification: Add comprehensive integration tests for loop nesting, nested conditions, and diamond graph patterns; add invariant checks for node state
- Test coverage: Only 0 test files found for workflow execution; missing tests for branch routing, loop boundaries, error propagation

**Node Type Configuration Schema:**
- Files: `lib/agentic/workflows/node_types.ex` (729 lines)
- Why fragile: Massive configuration dictionary with inconsistent nesting; no schema validation; adding new node types requires careful manual structure
- Safe modification: Extract to separate files per node category; use strict schema validation; generate documentation from schema
- Test coverage: No test file found validating all 20+ node type configurations against their declared inputs/outputs

**Conversation State Machine:**
- Files: `lib/agentic/conversations/conversation_server.ex` (290 lines)
- Why fragile: GenStateMachine with multiple states and transitions; timeout logic scattered; message processing order assumptions
- Safe modification: Add state machine diagrams; implement invariant checks for state transitions; add explicit timeout tests
- Test coverage: No tests found for ConversationServer behavior; state transitions untested

**Credential Encryption Module:**
- Files: `lib/agentic/credentials.ex` (236 lines)
- Why fragile: Silent failure on decryption; encryption/decryption dual paths not tested; migration path unclear
- Safe modification: Add comprehensive encryption tests; implement strict error handling; add audit logging for all crypto operations
- Test coverage: No encryption tests found; decryption failure paths untested

## Scaling Limits

**Database Connection Pool Default (10 connections):**
- Current capacity: 10 connections (default) specified in `config/runtime.exs`
- Limit: Will bottleneck at ~50-100 concurrent users depending on query latency
- Scaling path: Environment variable `POOL_SIZE` already configurable; implement monitoring and auto-scaling; consider connection pooler like PgBouncer

**Single Oban Queue for All Workflows:**
- Current capacity: Single `:workflows` queue processes jobs sequentially by default
- Limit: High-volume workflow execution will queue; no priority differentiation
- Scaling path: Implement multiple queues by priority; add queue configuration per workflow; monitor queue depth

**Memory Usage in Workflow Context:**
- Current capacity: Entire execution context stored in memory during traversal
- Limit: Large context objects (>1MB) will cause memory issues; no streaming for large result sets
- Scaling path: Implement context chunking; use persistent storage for large contexts; stream results instead of accumulating

**Conversation Registry Without Pruning:**
- Current capacity: Unlimited conversation processes in Registry
- Limit: Long-running system will accumulate dead processes; memory leaks possible
- Scaling path: Implement TTL cleanup; add registry monitoring; implement batch termination of idle conversations

## Known Bugs

**HTTP Request Node Type Definition Missing:**
- Symptoms: Node types include HTTP request but no corresponding processor file
- Files: `lib/agentic/workflows/node_types.ex` (lines 501-535), processor missing
- Trigger: Selecting HTTP Request node in workflow builder
- Workaround: None - will fail at execution time

**Missing Node Processors:**
- Symptoms: Multiple node types defined but no processor implementations
- Files: `lib/agentic/workflows/node_types.ex` defines nodes without corresponding processors in `lib/agentic/executions/node_processors/`
  - "ai_classify" - no classifier processor
  - "ai_extract" - no extractor processor
  - "extract_text" - no OCR processor
  - "code" - no JavaScript execution processor
  - "parse_json" - no JSON parser processor
  - "merge" - no merge processor
  - "loop" - loop logic not implemented
  - "switch" - switch routing not implemented
- Trigger: Attempting to execute workflows using these nodes
- Workaround: None - execution will fail with undefined processor

**Edge Condition Evaluation:**
- Symptoms: Edge routing logic uses undefined function `evaluate_edge_condition`
- Files: `lib/agentic/workers/workflow_executor.ex` (line 105), implementation unclear
- Trigger: Conditional edges in workflow execution
- Workaround: Avoid conditional edges for now

**AIPrompt Hardcoded Model Not Configurable:**
- Symptoms: Temperature and model parameters accepted in node config but silently ignored
- Files: `lib/agentic/executions/node_processors/ai_prompt.ex` (lines 18-19)
- Trigger: Using AI Prompt nodes with models other than default
- Workaround: Use AI Assistant nodes instead which properly load from credentials

## Test Coverage Gaps

**Workflow Execution Missing Integration Tests:**
- What's not tested: End-to-end workflow execution paths, branch routing, loop execution, error recovery
- Files: `lib/agentic/workers/workflow_executor.ex`
- Risk: Changes to execution logic can break core functionality undetected
- Priority: High - execution is the core feature

**Node Processor Tests Missing:**
- What's not tested: Individual node processors (HTTP, AI, conditions) with various input combinations
- Files: `lib/agentic/executions/node_processors/*`
- Risk: Processor bugs won't be caught; regression on provider API changes undetected
- Priority: High - processors handle external integration points

**Conversation Server State Machine Tests Missing:**
- What's not tested: State transitions, timeout behavior, message ordering, error recovery
- Files: `lib/agentic/conversations/conversation_server.ex`
- Risk: State corruption or lost messages in production
- Priority: High - stateful and complex

**Credential Encryption Tests Missing:**
- What's not tested: Encryption/decryption round-trip, key rotation, failure modes
- Files: `lib/agentic/credentials.ex`
- Risk: Silent security failures; data corruption on decryption
- Priority: Critical - security-sensitive

**LLM Adapter Tests Missing:**
- What's not tested: Response parsing, error handling, provider switching
- Files: `lib/agentic/llm/*.ex`
- Risk: Breaking changes on API updates undetected
- Priority: High - critical integration point

**Builder Live View Tests Missing:**
- What's not tested: Node/edge manipulation, graph visualization, configuration persistence
- Files: `lib/agentic_web/live/workflow_live/builder.ex`
- Risk: UI state corruption; configuration loss
- Priority: Medium - affects user experience

---

*Concerns audit: 2026-01-22*
