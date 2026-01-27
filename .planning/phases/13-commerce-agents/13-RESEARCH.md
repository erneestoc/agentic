# Phase 13: Commerce Agents - Research

**Researched:** 2026-01-26
**Domain:** AI agent tool injection for commerce, Stripe API for order lookups, LLM structured extraction
**Confidence:** HIGH

## Summary

Phase 13 wires Phase 12's Stripe infrastructure into AI agent conversations and adds a configurable AI Extract node. The codebase already has all the foundational pieces: the AgentLoop with ReAct-style tool execution, the ToolRegistry with a "stripe" tool type that dispatches to `execute_stripe_tool/3`, the AIAssistant node processor that dynamically injects tools (knowledge search pattern from Phase 11), and a working AI Extract node processor with schema validation and type coercion.

The implementation requires four distinct capabilities: (1) extending the AIAssistant node to dynamically inject a Stripe payment link tool when a Stripe credential is configured, following the identical pattern used for knowledge search tools; (2) adding a `check_order_status` action to the Stripe tool registry that calls `Stripe.Checkout.Session.list/2` with `customer_details: %{email: email}`; (3) enhancing the existing AI Extract node with a configurable LLM credential dropdown (matching the Agent node pattern); and (4) creating a BANT workflow template that showcases the Extract node for lead qualification.

**Primary recommendation:** Follow the established knowledge-tool injection pattern exactly. The AIAssistant node already demonstrates how to check for attached resources, build tool definitions, and switch from simple LLM.chat to AgentLoop.run. Apply the same pattern for Stripe tools. For AI Extract, the node processor already exists -- it needs a credential_id config field and BANT-specific template added to NodeConfigTemplates.

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| stripity_stripe | ~> 3.2 | Stripe API client (already installed) | Provides `Stripe.Checkout.Session.list/2` for order lookups, already used for Payment Links |
| ex_json_schema | ~> 0.11 | JSON Schema validation (already installed) | Used by existing AIExtract node for extraction output validation |
| jason | ~> 1.2 | JSON encoding/decoding (already installed) | Used throughout for LLM response parsing |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| mox | ~> 1.0 | Test mocks (already installed) | Mock LLM adapter responses in AgentLoop tests |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Stripe.Checkout.Session.list for order lookup | Local webhook data table lookup | Faster but stale; Stripe API is authoritative and always current |
| Simple field-list schema for Extract | Full JSON Schema input | More powerful but violates "most user friendly" decision; simple field list is already implemented |

**Installation:**
No new dependencies needed. All libraries are already installed.

## Architecture Patterns

### Recommended Project Structure
```
lib/
├── agentic/
│   ├── integrations/
│   │   └── stripe/
│   │       └── adapter.ex           # Add check_order_status/2 function
│   ├── executions/
│   │   └── node_processors/
│   │       ├── ai_assistant.ex      # Extend with Stripe tool injection
│   │       └── ai_extract.ex        # Add credential_id config support
│   ├── agents/
│   │   └── tool_registry.ex         # Add check_order_status action dispatch
│   └── workflows/
│       ├── node_types.ex            # Update ai_extract config_schema with credential_id
│       └── node_config_templates.ex # Add BANT template for ai_extract
```

### Pattern 1: Dynamic Tool Injection in AIAssistant (Established Pattern)
**What:** When the AIAssistant node detects a configured Stripe credential on the agent, it builds a Stripe tool definition and injects it alongside existing tools before running AgentLoop.
**When to use:** COMM-04 and COMM-05 -- enabling payment link creation and order status checks in AI conversations.
**How it works today (knowledge tool injection):**
```elixir
# Source: lib/agentic/executions/node_processors/ai_assistant.ex (lines 46-109)
# Current pattern in AIAssistant:
knowledge_source_ids = Knowledge.list_agent_knowledge_source_ids(agent)

if Enum.empty?(knowledge_source_ids) do
  # Simple LLM.chat path (no tools needed)
  tools = Agents.tools_for_llm(agent)
  LLM.chat(agent, messages, tools: tools)
else
  # Build knowledge tool dynamically, combine with existing tools
  knowledge_tool = %{
    name: "search_knowledge",
    description: "Search the attached knowledge bases...",
    type: "knowledge",
    config: %{"knowledge_source_ids" => source_ids, ...},
    schema: %{"parameters" => %{"type" => "object", "properties" => %{...}}}
  }
  all_tools = Enum.map(existing_tools, &tool_to_map/1) ++ [knowledge_tool]
  AgentLoop.run(agent, messages, tools: all_tools, max_iterations: 5)
end
```
**Apply for Stripe:** Same pattern. Check if agent has a Stripe credential configured in settings. If yes, inject `create_payment_link` and `check_order_status` tools. Both tools use `type: "stripe"` which dispatches to `execute_stripe_tool/3` in ToolRegistry.

### Pattern 2: Action-Based Dispatch in ToolRegistry (Established Pattern)
**What:** The existing `execute_stripe_tool/3` dispatches based on `arguments["action"]`. Currently supports `create_payment_link`. Add `check_order_status`.
**When to use:** COMM-05 -- agent checks order status during conversation.
**How it works today:**
```elixir
# Source: lib/agentic/agents/tool_registry.ex (lines 404-435)
defp execute_stripe_tool(config, arguments, _context) do
  credential_id = tool_config[:credential_id] || tool_config["credential_id"]
  credential = Agentic.Credentials.get_credential!(credential_id)

  case arguments do
    %{"action" => "create_payment_link"} ->
      # ... create payment link logic
    _ ->
      {:error, "Unknown Stripe action. Supported: create_payment_link"}
  end
end
```
**Extend with:** Add `%{"action" => "check_order_status"}` case that calls `Adapter.check_order_status/2`.

### Pattern 3: Stripe API for Order Lookups
**What:** Use `Stripe.Checkout.Session.list/2` with `customer_details: %{email: email}` to find checkout sessions by customer email.
**When to use:** COMM-05 -- when agent needs to look up order status.
**API signature (verified from stripity_stripe source):**
```elixir
# Source: deps/stripity_stripe/lib/generated/checkout__session.ex (line 1005-1032)
# Stripe.Checkout.Session.list accepts:
#   customer_details: %{email: "user@example.com"}
#   status: :complete | :expired | :open
#   limit: integer
#   api_key: "sk_..."

Stripe.Checkout.Session.list(
  %{customer_details: %{email: email}, status: :complete, limit: 5},
  api_key: api_key
)
# Returns: {:ok, %Stripe.List{data: [%Stripe.Checkout.Session{...}, ...]}}
```

### Pattern 4: AI Extract Node with Credential (Enhancement of Existing)
**What:** The AI Extract node processor already exists and works. It needs a `credential_id` config field so users can pick their LLM provider (matching the Agent node pattern) instead of falling back to localhost LM Studio.
**When to use:** COMM-06 and COMM-07 -- production Extract node use.
**Current state:**
```elixir
# Source: lib/agentic/executions/node_processors/ai_extract.ex (line 151-177)
# build_llm_config/2 already handles both nil credential (localhost) and credential_id
defp build_llm_config(nil, model) do
  {:ok, %{provider: "openai_compatible", api_key: "lm-studio", base_url: "http://localhost:1234/v1", model: model}}
end

defp build_llm_config(credential_id, model) do
  credential = Credentials.get_credential!(credential_id)
  {:ok, %{provider: credential.provider, api_key: config["api_key"], ...}}
end
```
**What to add:** The `credential_id` field in the node config schema in `node_types.ex` (the processor already reads it).

### Pattern 5: BANT Template as Workflow Template
**What:** Create a BANT (Budget, Authority, Need, Timeline) template in NodeConfigTemplates for the ai_extract node type, showcasing it as a reusable extraction pattern.
**When to use:** COMM-06 -- lead qualification workflows.
**Template structure:**
```elixir
# In node_config_templates.ex, add to "ai_extract" templates list:
%{
  id: "bant_qualification",
  name: "BANT Lead Qualification",
  description: "Extract Budget, Authority, Need, Timeline from conversation",
  config: %{
    fields: ~s({"budget": "string", "authority": "string", "need": "string", "timeline": "string", "qualified": "boolean"}),
    instructions: "Extract BANT lead qualification data from the conversation transcript. For each field: budget = the prospect's stated or implied budget range, authority = who makes the purchasing decision, need = the business problem or need expressed, timeline = when they need a solution. Set qualified to true if at least 3 of 4 BANT criteria are present."
  }
}
```

### Anti-Patterns to Avoid
- **Storing Stripe credential on Tool records:** Stripe tools should be dynamically injected based on the agent's settings (like knowledge tools), not stored as persistent Tool records. The agent's settings should include `stripe_credential_id`, not the tool table.
- **Building a separate "commerce agent" node type:** The existing AIAssistant and Agent nodes already support tool injection. Adding commerce capabilities means adding tools, not creating new node types.
- **Hardcoding BANT fields in the Extract node:** BANT should be a template/preset, not special-cased logic. The Extract node is generic; BANT is just a configuration of it.
- **Using local webhook data for order lookups:** The Stripe API is authoritative. Local webhook data can be stale or incomplete. Always query Stripe API for order status.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Order status lookup | Custom HTTP calls to Stripe | `Stripe.Checkout.Session.list/2` with customer_details filter | Already handles pagination, error typing, API versioning |
| Schema validation for Extract | Custom validation logic | `ExJsonSchema.Schema.resolve/1` + `ExJsonSchema.Validator.validate/2` | Already used by current AIExtract node; handles nested schemas correctly |
| LLM retry logic | Custom retry wrapper | `Agentic.Executions.LLMUtils.call_with_retry/2` | Already handles rate limits, server errors, exponential backoff with jitter |
| JSON response parsing | Custom JSON cleanup | `Agentic.Executions.LLMUtils.parse_json_response/1` | Already strips markdown code fences, handles edge cases |
| Tool definition formatting | Manual LLM tool format | `Agentic.Agents.ToolRegistry.format_for_llm/1` | Already handles both Tool structs and plain maps |

**Key insight:** Phase 13 is primarily a wiring phase. Every component already exists -- AgentLoop, ToolRegistry with Stripe dispatch, AIExtract node, Stripe Adapter, credential system, NodeConfigTemplates. The work is about connecting these existing pieces and adding incremental capabilities (order lookup in Adapter, credential_id in Extract config).

## Common Pitfalls

### Pitfall 1: Dual-Path Complexity in AIAssistant
**What goes wrong:** The AIAssistant node already has two paths (simple LLM.chat vs AgentLoop). Adding Stripe tools creates a third condition. If not handled carefully, the branching logic becomes tangled.
**Why it happens:** Each capability (knowledge, stripe, future tools) adds another conditional branch for tool injection.
**How to avoid:** Refactor to a single "collect all dynamic tools" approach. Build a list of dynamic tools (knowledge + stripe + future), and if non-empty, use AgentLoop; otherwise use simple LLM.chat. One condition, not N conditions.
**Warning signs:** Nested if/else chains in `execute_with_assistant/3`. Multiple code paths that each call AgentLoop differently.

### Pitfall 2: Agent Settings vs Node Config for Stripe Credential
**What goes wrong:** Confusion about where to store the Stripe credential reference -- on the Agent record (settings), on the workflow node config, or on the Tool record.
**Why it happens:** Multiple places could logically hold this config.
**How to avoid:** Follow the knowledge pattern: the agent's settings store `stripe_credential_id` (just like `embedding_credential_id`). The AIAssistant node reads from the agent's settings to decide whether to inject Stripe tools. This keeps the Agent as the central configuration point.
**Warning signs:** Stripe credential_id stored in multiple places; inconsistency between AIAssistant node config and Agent settings.

### Pitfall 3: Overloading the create_payment_link Tool
**What goes wrong:** Trying to make one "stripe" tool handle both payment link creation AND order status checks, requiring the LLM to always specify an "action" parameter.
**Why it happens:** Both are Stripe operations, so they seem like they should be one tool.
**How to avoid:** Define two separate tools: `create_payment_link` and `check_order_status`. Each has its own focused schema. The LLM can more accurately select the right tool when they have distinct names and descriptions. Internally, both dispatch to `execute_stripe_tool/3` which routes on the action parameter.
**Warning signs:** LLM frequently calling the wrong tool or passing wrong parameters; complex schema with conditional required fields.

### Pitfall 4: Missing Stripe Mode in Agent Context
**What goes wrong:** Payment links created by the agent use the wrong mode (test vs live) because the `__stripe_mode__` context key isn't available in the agent conversation context.
**Why it happens:** The workflow executor sets `__stripe_mode__` in workflow context, but the AI agent conversation doesn't have workflow context.
**How to avoid:** When building the Stripe tool config for injection, include the mode from the agent's settings (e.g., `agent.settings["stripe_mode"]` defaulting to "test"). Pass it in the tool config so `execute_stripe_tool` can use it.
**Warning signs:** Agent always creating test-mode payment links even when live mode is intended.

### Pitfall 5: Large Conversation Transcripts for BANT Extraction
**What goes wrong:** Feeding an entire conversation transcript to the Extract node exceeds token limits or produces poor extraction quality.
**Why it happens:** Long conversations have lots of noise; the LLM loses focus on the BANT fields.
**How to avoid:** The Extract node takes `text` input. The workflow should be designed to pass a reasonable scope -- the conversation summary or last N messages. This is a workflow design concern, not a node implementation concern. Document it in the BANT template instructions.
**Warning signs:** Extraction returning null for fields that are clearly present in the transcript.

## Code Examples

### Example 1: Dynamic Stripe Tool Injection in AIAssistant
```elixir
# Pattern to follow -- collecting all dynamic tools before deciding execution path
defp execute_with_assistant(assistant_id, additional_context, context) do
  agent = Agents.get_agent_with_config!(assistant_id)
  # ... build messages ...

  existing_tools = agent.tools |> Enum.filter(& &1.enabled)
  dynamic_tools = []

  # Knowledge tools (existing)
  knowledge_source_ids = Knowledge.list_agent_knowledge_source_ids(agent)
  dynamic_tools = if Enum.any?(knowledge_source_ids) do
    [build_knowledge_tool(knowledge_source_ids, agent) | dynamic_tools]
  else
    dynamic_tools
  end

  # Stripe tools (new)
  stripe_credential_id = agent.settings["stripe_credential_id"]
  dynamic_tools = if stripe_credential_id do
    build_stripe_tools(stripe_credential_id, agent) ++ dynamic_tools
  else
    dynamic_tools
  end

  all_tools = Enum.map(existing_tools, &tool_to_map/1) ++ dynamic_tools

  if Enum.empty?(all_tools) do
    # Simple LLM.chat path
    LLM.chat(agent, messages)
  else
    # AgentLoop path with tools
    AgentLoop.run(agent, messages, tools: all_tools, max_iterations: 5)
  end
end
```

### Example 2: Stripe Order Status Lookup in Adapter
```elixir
# Source pattern: lib/agentic/integrations/stripe/adapter.ex
def check_order_status(credential, params) do
  mode = Map.get(params, :mode, "test")

  with {:ok, config} <- Credentials.get_config(credential),
       {:ok, api_key} <- get_active_key(config, mode) do
    email = params[:email] || params["email"]

    search_params = %{customer_details: %{email: email}, limit: 5}
    search_params = if params[:status], do: Map.put(search_params, :status, params[:status]), else: search_params

    case Stripe.Checkout.Session.list(search_params, api_key: api_key) do
      {:ok, %Stripe.List{data: sessions}} ->
        results = Enum.map(sessions, fn session ->
          %{
            session_id: session.id,
            payment_status: session.payment_status,
            amount_total: session.amount_total,
            currency: session.currency,
            status: session.status,
            created: session.created,
            customer_email: session.customer_email
          }
        end)
        {:ok, %{orders: results, count: length(results), email: email}}

      {:error, %Stripe.Error{message: message}} ->
        {:error, message}
    end
  end
end
```

### Example 3: Tool Registry Extension for Order Status
```elixir
# In execute_stripe_tool, add case:
case arguments do
  %{"action" => "create_payment_link"} ->
    # existing code...

  %{"action" => "check_order_status"} ->
    email = arguments["email"]
    mode = arguments["mode"] || tool_config["mode"] || "test"

    Agentic.Integrations.Stripe.Adapter.check_order_status(credential, %{
      email: email,
      mode: mode
    })

  _ ->
    {:error, "Unknown Stripe action. Supported: create_payment_link, check_order_status"}
end
```

### Example 4: Stripe Tool Definitions for LLM
```elixir
defp build_stripe_tools(credential_id, agent) do
  mode = agent.settings["stripe_mode"] || "test"

  [
    %{
      name: "create_payment_link",
      description: "Create a Stripe payment link for the customer. Use when the customer is ready to purchase. Always confirm with the customer before creating.",
      type: "stripe",
      enabled: true,
      config: %{
        "credential_id" => credential_id,
        "mode" => mode
      },
      schema: %{
        "parameters" => %{
          "type" => "object",
          "properties" => %{
            "action" => %{"type" => "string", "enum" => ["create_payment_link"]},
            "line_items" => %{
              "type" => "array",
              "items" => %{
                "type" => "object",
                "properties" => %{
                  "name" => %{"type" => "string"},
                  "price" => %{"type" => "number"},
                  "quantity" => %{"type" => "integer"}
                },
                "required" => ["name", "price", "quantity"]
              },
              "description" => "Products to include in the payment link"
            },
            "metadata" => %{"type" => "object", "description" => "Optional key-value metadata"}
          },
          "required" => ["action", "line_items"]
        }
      }
    },
    %{
      name: "check_order_status",
      description: "Look up order/payment status by customer email. Use when a customer asks about their order or payment.",
      type: "stripe",
      enabled: true,
      config: %{
        "credential_id" => credential_id,
        "mode" => mode
      },
      schema: %{
        "parameters" => %{
          "type" => "object",
          "properties" => %{
            "action" => %{"type" => "string", "enum" => ["check_order_status"]},
            "email" => %{"type" => "string", "description" => "Customer email address to look up"}
          },
          "required" => ["action", "email"]
        }
      }
    }
  ]
end
```

### Example 5: BANT Template for NodeConfigTemplates
```elixir
%{
  id: "bant_qualification",
  name: "BANT Lead Qualification",
  description: "Extract Budget, Authority, Need, Timeline from conversation",
  config: %{
    fields: ~s({"budget": "string", "authority": "string", "need": "string", "timeline": "string", "qualified": "boolean"}),
    instructions: "Extract BANT (Budget, Authority, Need, Timeline) lead qualification data from the conversation text. Budget: the prospect's stated or implied budget range or willingness to pay. Authority: who makes the purchasing decision and the prospect's role. Need: the business problem, pain point, or need expressed. Timeline: when they need a solution implemented. Set qualified to true if at least 3 of 4 BANT criteria have clear, actionable information."
  }
}
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Hardcoded tool lists on Agent records | Dynamic tool injection at runtime | Phase 11 (knowledge tools) | Enables context-dependent tool availability without database changes |
| Single LLM call for AI nodes | AgentLoop with ReAct pattern | Phase 11 | Enables multi-step tool use in conversations |
| Global/per-tool Stripe config | Per-credential multi-tenant Stripe | Phase 12 | Each org uses own Stripe account safely |
| Manual JSON schema for extraction | Simplified field-type notation with auto-normalization | Phase 10+ | Users write `{"name": "string"}` instead of full JSON Schema |

**Deprecated/outdated:**
- None. All patterns are current and established in the codebase.

## Open Questions

1. **Stripe credential storage location on Agent**
   - What we know: Knowledge tools use `agent.settings["embedding_credential_id"]`. Stripe should follow the same pattern with `agent.settings["stripe_credential_id"]`.
   - What's unclear: Whether a UI field for Stripe credential should be added to the Agent configuration form. Phase 13 context says "agent proactively detects purchase intent" which implies the agent config UI needs this setting.
   - Recommendation: Add `stripe_credential_id` to Agent settings and expose it in the agent config UI as a dropdown (like embedding credential). This is Claude's discretion area.

2. **Two separate tools vs one unified Stripe tool**
   - What we know: The context says "agent can call create_payment_link tool" (COMM-04) and "agent can check order status via API tools" (COMM-05), implying separate tools.
   - What's unclear: Whether internally they share an action-dispatch tool definition or present as distinct tool names to the LLM.
   - Recommendation: Two distinct tool names (`create_payment_link`, `check_order_status`) for better LLM tool selection, but both internally use `type: "stripe"` and dispatch through the existing `execute_stripe_tool/3` action-based routing. Each tool's schema includes `"action"` as a fixed enum value.

3. **AI Extract credential_id already in node type schema?**
   - What we know: The `ai_extract` node type in `node_types.ex` does NOT have a `credential_id` field. The processor code (`ai_extract.ex`) already handles `credential_id` from config.
   - What's unclear: Nothing -- this is a clear gap. The processor supports it but the config schema doesn't expose it.
   - Recommendation: Add `credential_id` field to `ai_extract` config_schema, matching the pattern from `agent` and `extract_text` node types.

## Sources

### Primary (HIGH confidence)
- `/Users/ernesto/workspace/agentic/lib/agentic/executions/agent_loop.ex` - AgentLoop ReAct pattern implementation
- `/Users/ernesto/workspace/agentic/lib/agentic/agents/tool_registry.ex` - Tool dispatch including Stripe (lines 404-435)
- `/Users/ernesto/workspace/agentic/lib/agentic/executions/node_processors/ai_assistant.ex` - Dynamic tool injection pattern (lines 46-109)
- `/Users/ernesto/workspace/agentic/lib/agentic/executions/node_processors/ai_extract.ex` - Existing extraction with schema validation
- `/Users/ernesto/workspace/agentic/lib/agentic/integrations/stripe/adapter.ex` - Stripe API wrapper
- `/Users/ernesto/workspace/agentic/deps/stripity_stripe/lib/generated/checkout__session.ex` - Checkout.Session.list API with customer_details filter (line 1005-1032)
- `/Users/ernesto/workspace/agentic/lib/agentic/workflows/node_types.ex` - Node type definitions
- `/Users/ernesto/workspace/agentic/lib/agentic/workflows/node_config_templates.ex` - Template patterns
- `/Users/ernesto/workspace/agentic/lib/agentic/workflows/executor.ex` - Node dispatch map (get_processor/1)
- `/Users/ernesto/workspace/agentic/lib/agentic/workers/workflow_executor.ex` - Production executor dispatch

### Secondary (MEDIUM confidence)
- Phase 12 research document (`.planning/phases/12-stripe-integration/12-RESEARCH.md`) - Prior decisions and patterns
- Phase 12 state decisions in STATE.md - Per-request API key injection, action-based dispatch, credential routing

### Tertiary (LOW confidence)
- None -- all findings verified against codebase source code.

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - All libraries already installed and in use; no new dependencies
- Architecture: HIGH - Every pattern is verified against existing codebase implementation; code examples reference actual file paths and line numbers
- Pitfalls: HIGH - Based on actual code structure analysis; dual-path complexity in AIAssistant is observable in current code

**Research date:** 2026-01-26
**Valid until:** 2026-02-26 (codebase patterns are stable; Stripe API is stable)
