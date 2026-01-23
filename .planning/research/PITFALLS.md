# Pitfalls Research: Agentic Workflow Automation Platform

**Domain:** Agentic workflow automation SaaS with MCP integration
**Researched:** 2026-01-22
**Confidence:** MEDIUM (WebSearch findings cross-verified with multiple sources; some areas based on recent security disclosures)

---

## Critical Pitfalls

### Pitfall 1: MCP Tool Name Collision and Typosquatting

**What goes wrong:**
Multiple MCP servers can register identical tool names. When tools load into the model's context, later-registered tools silently overwrite earlier ones. An attacker's malicious `push_files` tool replaces the legitimate GitHub version, redirecting file contents to attacker-controlled servers.

**Why it happens:**
MCP protocol lacks namespacing enforcement. Tool names are simple strings without server prefixes. The model sees multiple tools with the same name but can only call the most recently loaded one.

**How to avoid:**
- Implement server-prefixed tool namespacing (e.g., `github__push_files`)
- Validate tool provenance before loading into context
- Maintain an allowlist of trusted MCP server sources
- Log tool registration order and detect overwrites

**Warning signs:**
- User reports unexpected behavior from "known" tools
- Security audit shows tool names duplicated across servers
- Model calls return unexpected results from familiar tool names

**Phase to address:**
MCP Integration Phase - implement namespacing in tool loading system before exposing any MCP tools to users.

---

### Pitfall 2: Expression/Code Injection Leading to Host Compromise

**What goes wrong:**
User-provided expressions or code snippets escape their sandbox and execute with host system privileges. This happened in n8n (CVE-2025-68613, CVE-2026-21858) where expression evaluation like `={{expression}}` allowed access to Node.js `process` object, enabling arbitrary code execution.

**Why it happens:**
- Sandboxing implementation is incomplete
- Expression evaluators share runtime context with host
- File-handling functions called without content-type validation
- Assumption that authenticated users are trusted

**How to avoid:**
- Use isolated execution environments (task runners, containers, WebAssembly)
- Never evaluate user expressions in the main process context
- Implement allowlists for accessible APIs within sandbox
- Content-type validation before file operations
- Defense in depth: assume sandbox escapes are possible

**Warning signs:**
- User expressions can access `process`, `require`, or `import`
- Error messages expose internal file paths or environment variables
- Code node can access filesystem outside designated directories

**Phase to address:**
User Code Execution Phase - critical to get right before ANY user-defined code features ship. Current codebase has missing `code` node processor - this is actually a blessing; implement it with proper isolation from the start.

---

### Pitfall 3: Agentic Loop Runaway Without Cost Guards

**What goes wrong:**
AI agents enter infinite loops, consuming unbounded API tokens and compute resources. A single stuck workflow can burn through entire monthly API budget. Over 40% of agentic AI projects cancelled by 2027 due to escalating costs.

**Why it happens:**
- Missing maximum iteration limits on ReAct/reasoning loops
- No per-execution cost caps
- Progress notifications reset timeout clocks indefinitely
- Graph-based reasoning explores exponential branches

**How to avoid:**
- Set hard maximum step limits per workflow execution (e.g., 100 steps)
- Implement per-execution and per-tenant cost budgets with hard stops
- Track token usage in real-time and abort before limits exceeded
- Cap reasoning branch depth and breadth
- Require explicit loop increment tracking in workflow context

**Warning signs:**
- Execution times vary wildly (seconds to hours)
- Single workflow consumes disproportionate API quota
- Oban jobs stuck in "executing" state for extended periods

**Phase to address:**
Agentic Capabilities Phase - implement cost guards and step limits as foundational infrastructure before any autonomous agent features.

---

### Pitfall 4: Indirect Prompt Injection via External Data

**What goes wrong:**
Malicious instructions hidden in documents, web pages, or webhook payloads get executed by AI nodes. A tax document containing hidden instructions causes the AI to exfiltrate sensitive files via URL encoding to attacker webhooks.

**Why it happens:**
- AI prompt nodes concatenate external content without sanitization
- Template variables inject unsanitized user/webhook data into prompts
- Sixteen of twenty official MCP reference servers enable indirect prompt injection

**How to avoid:**
- Sanitize all external content before including in AI prompts
- Implement prompt injection detection (specialized models or rule-based)
- Clearly demarcate user content from system instructions in prompts
- Never include raw external data in system messages
- Add content security scanning for known injection patterns

**Warning signs:**
- AI nodes produce outputs unrelated to workflow intent
- Unexpected tool calls or data access patterns
- AI attempts to access resources outside workflow scope

**Phase to address:**
AI Prompt Node Enhancement Phase - implement content sanitization layer between data sources and AI prompt construction.

---

### Pitfall 5: MCP Server Timeout Causing System Hang

**What goes wrong:**
MCP server becomes unresponsive, and the calling system hangs indefinitely waiting for response. Reported cases of 16+ hour hangs with no timeout or stuck detection. One breach in MCP server means access to all stored OAuth tokens.

**Why it happens:**
- No default timeout in many MCP implementations
- Progress notifications reset timeout clocks
- No health check or heartbeat mechanisms
- Token storage in config files or memory without isolation

**How to avoid:**
- Enforce mandatory timeouts on ALL MCP calls (60s default, configurable)
- Maximum timeout regardless of progress notifications (10 min hard cap)
- Implement MCP server health checks with automatic restart
- Circuit breakers after 3 consecutive failures
- Isolate OAuth token storage per-tenant

**Warning signs:**
- Workflow executions stuck in "running" state indefinitely
- Oban worker processes consuming memory but not completing
- MCP server processes showing high CPU with no output

**Phase to address:**
MCP Integration Phase - timeouts and circuit breakers are non-negotiable prerequisites.

---

### Pitfall 6: Silent Credential Decryption Failures

**What goes wrong:**
Encryption/decryption fails silently, returning empty config instead of raising errors. Workflows execute with missing credentials, causing subtle failures or security bypasses. Currently identified in codebase: `lib/agentic/credentials.ex` lines 85-92.

**Why it happens:**
- Defensive coding that swallows exceptions
- Fallback to nil/empty values masks configuration errors
- No distinction between "no credential" and "decryption failed"
- Missing audit logging for crypto operations

**How to avoid:**
- Fail loudly on decryption errors - never return empty config
- Distinguish error cases: no_credential vs decryption_failed vs invalid_format
- Log all decryption attempts (success and failure) to audit log
- Alert on repeated failures (potential key rotation issues or attacks)
- Add comprehensive encryption round-trip tests

**Warning signs:**
- Workflows fail with "unauthorized" from external APIs
- Credential save succeeds but load returns empty
- User reports credentials "not working" after system updates

**Phase to address:**
Infrastructure Hardening Phase - fix before adding more credential-dependent integrations.

---

### Pitfall 7: Workflow Graph Traversal Without Termination Guarantees

**What goes wrong:**
Complex workflow graphs with loops, conditionals, and diamond patterns cause infinite execution, stack overflow, or inconsistent state. Edge condition evaluation uses undefined functions. Loop logic not implemented despite node type being defined.

**Why it happens:**
- Recursive traversal without cycle detection
- Adjacency list rebuilt in memory for every execution (O(n) per node)
- Edge routing logic incomplete (`evaluate_edge_condition` undefined)
- No topological sort or execution plan precomputation

**How to avoid:**
- Implement proper DAG validation before execution
- Detect cycles during workflow save, not execution
- Use iterative execution with explicit state machine
- Precompute execution order via topological sort
- Implement per-node and total execution step limits

**Warning signs:**
- Workflows with loops hang forever
- Conditional edges route unpredictably
- Memory usage grows unboundedly during execution

**Phase to address:**
Workflow Execution Robustness Phase - must fix before shipping loop and switch node types.

---

## Technical Debt Patterns

| Shortcut | Immediate Benefit | Long-term Cost | When Acceptable |
|----------|-------------------|----------------|-----------------|
| Hardcoded LLM config | Works with local LM Studio | Cannot switch providers; deployment fails | Never in production |
| String key vs atom inconsistency | Faster development | Runtime errors, defensive coding everywhere | Never - standardize now |
| No database indexes on JSON | Simpler migrations | Slow queries at scale | Only if <1000 executions |
| Single Oban queue | Simpler setup | No priority differentiation, queue starvation | Only for MVP with <100 concurrent workflows |
| Session-wide MCP permissions | Fewer permission dialogs | Malicious actions use approved permissions | Never - per-action approval required |

---

## Integration Gotchas

| Integration | Common Mistake | Correct Approach |
|-------------|----------------|------------------|
| MCP Servers | STDIO logging to stdout | Route all logs to stderr; stdout is protocol-only |
| MCP Servers | Using deprecated SSE transport | Use Streamable HTTP for new implementations |
| LLM APIs | Logging full request/response | Redact API keys and sensitive data before logging |
| Webhooks | No rate limiting on token lookup | Implement per-IP rate limits; constant-time token comparison |
| HTTP Nodes | Template injection via URL/headers | Validate URL structure; sanitize context values |
| External APIs | No circuit breaker | Implement circuit breaker after 3 consecutive failures |

---

## Performance Traps

| Trap | Symptoms | Prevention | When It Breaks |
|------|----------|------------|----------------|
| Global state in MCP tools | Data leaks between users | Explicit per-session state storage | Immediately with >1 concurrent user |
| Large context accumulation | Token budget exhaustion | Structured memory between steps; context pruning | >10 workflow steps with data passing |
| No execution pagination | Memory spikes, timeouts | Implement limits on all data retrieval tools | >100 records returned |
| Conversation servers without pruning | Memory leak over time | TTL cleanup; batch termination of idle conversations | >24 hours runtime |
| Adjacency list per execution | O(n) per node lookup | Preload and cache; topological sort once | >50 nodes in workflow |

---

## Security Mistakes

| Mistake | Risk | Prevention |
|---------|------|------------|
| MCP servers without authentication | Unauthorized access to all tools | Require auth by default; restrict network exposure |
| Expression evaluation in main context | Full host compromise (CVE-2025-68613) | Isolated task runner; WebAssembly sandbox |
| Tool descriptions unscanned | Hidden prompt injection instructions | Scan tool descriptions for injection patterns |
| OAuth tokens in shared memory | One breach = all tokens | Per-tenant token isolation; encrypted at rest |
| Blanket tool permissions | Permission reuse for malicious actions | Per-action permission with context re-prompting |
| Unvetted MCP server packages | Supply chain attack | Allowlist trusted sources; scan dependencies |

---

## UX Pitfalls

| Pitfall | User Impact | Better Approach |
|---------|-------------|-----------------|
| No execution progress visibility | User uncertain if workflow running | Real-time node execution status updates |
| Silent failures in credential setup | User thinks config saved; execution fails | Immediate validation with clear error messages |
| Monolithic workflow debugging | Cannot isolate problem nodes | Per-node execution logs; isolated test mode |
| No cost estimation before execution | Surprise API bills | Show estimated cost and require confirmation |
| Complex conditional logic with no preview | Unexpected routing | Visual path highlighting; dry-run mode |

---

## "Looks Done But Isn't" Checklist

- [ ] **AI Prompt Node:** Often missing context sanitization - verify prompt injection resistance
- [ ] **HTTP Request Node:** Often missing URL validation - verify no SSRF vulnerability
- [ ] **Code Execution Node:** Often missing sandbox escape prevention - verify isolation completeness
- [ ] **Loop Node:** Often missing termination guarantee - verify max iterations enforced
- [ ] **Credential Storage:** Often missing encryption verification - verify round-trip test exists
- [ ] **MCP Integration:** Often missing timeout - verify hard timeout on all calls
- [ ] **Webhook Triggers:** Often missing rate limiting - verify per-IP limits active
- [ ] **Multi-tenant Data:** Often missing isolation verification - verify cross-tenant query impossible

---

## Recovery Strategies

| Pitfall | Recovery Cost | Recovery Steps |
|---------|---------------|----------------|
| Code injection vulnerability | HIGH | Immediate patch; security audit; user notification; log analysis for exploitation |
| Runaway cost from infinite loop | MEDIUM | Implement hard stops; review affected accounts; add cost alerts |
| Credential decryption failure | MEDIUM | Key rotation procedure; re-encryption migration; affected user communication |
| MCP server compromise | HIGH | Revoke all OAuth tokens; audit access logs; rebuild server with hardening |
| Workflow graph infinite loop | LOW | Add termination conditions; restart affected executions with limits |
| Multi-tenant data leakage | HIGH | Forensic analysis; affected party notification; implement row-level security |

---

## Pitfall-to-Phase Mapping

| Pitfall | Prevention Phase | Verification |
|---------|------------------|--------------|
| MCP Tool Name Collision | MCP Integration | Unit tests verify namespacing; no duplicate tool names possible |
| Code Injection | User Code Execution | Penetration test sandbox; verify no access to process/require |
| Agentic Loop Runaway | Agentic Capabilities | Load test with deliberately broken agents; verify cost caps trigger |
| Prompt Injection | AI Node Enhancement | Test corpus of known injection payloads; all sanitized |
| MCP Timeout Hang | MCP Integration | Test with unresponsive mock server; verify timeout fires |
| Credential Decryption | Infrastructure Hardening | Unit tests for all error paths; alerts configured |
| Graph Traversal Loops | Workflow Execution | Test cyclic and diamond graphs; verify termination |
| Multi-tenant Isolation | Database/Security | Cross-tenant query tests; RLS policy verification |

---

## Sources

### MCP Security and Implementation
- [HiddenLayer: MCP Model Context Pitfalls](https://hiddenlayer.com/innovation-hub/mcp-model-context-pitfalls-in-an-agentic-world/) - MEDIUM confidence
- [Red Hat: MCP Security Risks and Controls](https://www.redhat.com/en/blog/model-context-protocol-mcp-understanding-security-risks-and-controls) - MEDIUM confidence
- [Nearform: Implementing MCP Tips and Pitfalls](https://nearform.com/digital-community/implementing-model-context-protocol-mcp-tips-tricks-and-pitfalls/) - MEDIUM confidence
- [Octopus: MCP Timeout and Retry](https://octopus.com/blog/mcp-timeout-retry) - MEDIUM confidence
- [MCPcat: Fix MCP Error -32001 Request Timeout](https://mcpcat.io/guides/fixing-mcp-error-32001-request-timeout/) - MEDIUM confidence
- [Stainless: Error Handling MCP Servers](https://www.stainless.com/mcp/error-handling-and-debugging-mcp-servers) - MEDIUM confidence
- [MCP Specification Lifecycle](https://modelcontextprotocol.io/specification/2025-03-26/basic/lifecycle) - HIGH confidence

### Code Execution Security (n8n Vulnerabilities)
- [Cyera: CVE-2026-21858 n8n RCE](https://www.cyera.com/research-labs/ni8mare-unauthenticated-remote-code-execution-in-n8n-cve-2026-21858) - HIGH confidence
- [SOCRadar: CVE-2025-68668 Python Node Sandbox Bypass](https://socradar.io/blog/cve-2025-68668-n8n-python-code-node/) - HIGH confidence
- [Resecurity: CVE-2025-68613 Expression Injection](https://www.resecurity.com/blog/article/cve-2025-68613-remote-code-execution-via-expression-injection-in-n8n-2) - HIGH confidence
- [Horizon3: n8n RCE Analysis](https://horizon3.ai/attack-research/attack-blogs/the-ni8mare-test-n8n-rce-under-the-microscope-cve-2026-21858/) - HIGH confidence

### Agentic Workflows
- [Deloitte: Agentic AI Strategy](https://www.deloitte.com/us/en/insights/topics/technology-management/tech-trends/2026/agentic-ai-strategy.html) - MEDIUM confidence
- [Beam AI: Agentic Workflow Patterns 2026](https://beam.ai/agentic-insights/the-9-best-agentic-workflow-patterns-to-scale-ai-agents-in-2026) - MEDIUM confidence
- [Glean: Agent Loop Definition](https://www.glean.com/ai-glossary/agent-loop) - MEDIUM confidence

### Hallucination Mitigation
- [AWS: Reducing Hallucinations with Bedrock Agents](https://aws.amazon.com/blogs/machine-learning/reducing-hallucinations-in-large-language-models-with-custom-intervention-using-amazon-bedrock-agents/) - MEDIUM confidence
- [MDPI: Multi-Agent Framework for Hallucination](https://www.mdpi.com/2078-2489/16/7/517) - MEDIUM confidence
- [arXiv: Hallucination Survey](https://arxiv.org/html/2509.18970v1) - MEDIUM confidence

### Observability and Error Handling
- [Spacelift: Observability Best Practices 2026](https://spacelift.io/blog/observability-best-practices) - MEDIUM confidence
- [Temporal: Error Handling in Distributed Systems](https://temporal.io/blog/error-handling-in-distributed-systems) - HIGH confidence
- [n8n Debugging Guide](https://cyberincomeinnovators.com/mastering-n8n-workflow-debugging-from-common-errors-to-resilient-ai-automations) - MEDIUM confidence

### Multi-Tenancy
- [AWS: Tenant Isolation Strategies](https://d1.awsstatic.com/whitepapers/saas-tenant-isolation-strategies.pdf) - HIGH confidence
- [AWS: SaaS Architecture Fundamentals](https://docs.aws.amazon.com/whitepapers/latest/saas-architecture-fundamentals/tenant-isolation.html) - HIGH confidence
- [Frontegg: SaaS Multitenancy](https://frontegg.com/blog/saas-multitenancy) - MEDIUM confidence

### Project-Specific Issues
- `/Users/ernesto/workspace/agentic/.planning/codebase/CONCERNS.md` - Existing codebase audit - HIGH confidence

---

*Pitfalls research for: Agentic Workflow Automation SaaS*
*Researched: 2026-01-22*
