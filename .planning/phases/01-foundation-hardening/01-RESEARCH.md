# Phase 1: Foundation Hardening - Research

**Researched:** 2026-01-22
**Domain:** Elixir/Phoenix security, credential handling, workflow execution, multi-tenancy
**Confidence:** HIGH

## Summary

This phase addresses three critical infrastructure gaps: silent credential decryption failures, incomplete edge condition evaluation, and missing organization-scoping on database queries. Research confirms these are well-understood patterns in the Elixir/Phoenix ecosystem with established solutions.

The codebase already has the foundational patterns in place (contexts with `organization_id` parameters, workflow edge condition stubs, credential encryption infrastructure). The fixes are about completing and hardening existing code rather than introducing new architectural patterns.

**Primary recommendation:** Fix each issue at its source with explicit error handling, complete the edge condition evaluation implementation, and use Ecto's `prepare_query/3` callback or explicit context function auditing for org-scoping enforcement.

## Standard Stack

The established libraries/tools for this domain:

### Core (Already in Codebase)
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Ecto | ~> 3.13 | Database queries with org-scoping | Built-in `prepare_query/3` callback for query interception |
| Phoenix.PubSub | ~> 2.1 | Real-time error notifications | Already used for execution updates |
| Logger | built-in | Audit logging for credential operations | Standard Elixir logging |
| Oban | ~> 2.18 | Background job processing | Already handles workflow execution |

### Supporting (For Enhanced Implementation)
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| EctoTenancyEnforcer | ~> 0.4 | Automatic tenant query enforcement | Optional if `prepare_query` too complex |
| Mox | ~> 1.2 | Test mocking for credential decryption | Testing error scenarios |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| `prepare_query/3` | Manual query auditing | Manual is simpler but more error-prone |
| Raising exceptions on decryption | Error tuples with explicit handling | Exceptions ensure immediate visibility |
| Edge condition map matching | Expression evaluator library | Map matching sufficient for current needs |

**No new dependencies required.** All fixes use existing Elixir/Phoenix/Ecto capabilities.

## Architecture Patterns

### Recommended Error Handling for Credentials

**Pattern: Fail Loudly with Specific Errors**

The current code silently returns `%{}` on decryption failure (lines 85-92 in `credentials.ex`). This violates Elixir's "fail fast" convention for non-recoverable errors.

**Correct approach:**
```elixir
# Source: Elixir School - Error Handling best practices
# Pattern: Return error tuples for recoverable, raise for non-recoverable

def get_config(%Credential{config: encrypted_config}) when is_binary(encrypted_config) do
  case decrypt_config(encrypted_config) do
    {:ok, config} -> {:ok, config}
    {:error, reason} -> {:error, {:decryption_failed, reason}}
  end
end

def get_config(%Credential{config: nil}), do: {:error, :no_config}
def get_config(_), do: {:error, :invalid_credential}

# Bang version for callers who want exception behavior
def get_config!(%Credential{} = credential) do
  case get_config(credential) do
    {:ok, config} -> config
    {:error, reason} -> raise Agentic.CredentialError, reason: reason
  end
end
```

### Recommended Edge Condition Evaluation Pattern

**Pattern: Exhaustive Pattern Matching with Explicit Default**

The current implementation in `workflow_executor.ex` (lines 122-136) has the right structure but lacks comprehensive condition types. The condition node processor already handles field evaluation properly.

**Complete edge condition evaluation:**
```elixir
# Source: Codebase workflow_executor.ex pattern, extended
defp evaluate_edge_condition(%{condition: nil}, _output), do: true
defp evaluate_edge_condition(%{condition: condition}, _output) when condition == %{}, do: true

defp evaluate_edge_condition(%{condition: condition}, output) when is_map(condition) do
  case condition do
    # Handle-based conditions (current implementation)
    %{"type" => "output_equals", "handle" => handle, "value" => expected} ->
      get_output_value(output, handle) == expected

    %{"type" => "output_truthy", "handle" => handle} ->
      !!get_output_value(output, handle)

    # Boolean result conditions (for condition nodes)
    %{"type" => "boolean_result", "expected" => expected} ->
      output[:result] == expected || output["result"] == expected

    # Field comparison conditions
    %{"type" => "field_equals", "field" => field, "value" => expected} ->
      get_nested_value(output, field) == expected

    %{"type" => "field_contains", "field" => field, "value" => substring} ->
      field_value = get_nested_value(output, field)
      is_binary(field_value) && String.contains?(field_value, substring)

    # Unknown condition type - log and allow (fail open for backwards compat)
    unknown ->
      Logger.warning("Unknown edge condition type: #{inspect(unknown)}")
      true
  end
end

defp get_output_value(output, handle) do
  Map.get(output, handle) || Map.get(output, to_string(handle))
end

defp get_nested_value(map, field) when is_binary(field) do
  field
  |> String.split(".")
  |> Enum.reduce(map, fn key, acc ->
    case acc do
      %{^key => value} -> value
      m when is_map(m) -> Map.get(m, key)
      _ -> nil
    end
  end)
end
```

### Recommended Org-Scoping Pattern

**Pattern: Explicit Context Function Parameters**

The codebase already follows the recommended pattern - context functions accept `%Organization{}` as first parameter. The issue is some query functions (like `get_workflow!`, `get_credential!`) bypass this by taking only an ID.

**Two approaches:**

**Option A: Audit and Fix All Callers (Recommended for this codebase)**
- Find all `get_*!/1` functions that take only ID
- Ensure all callers verify org ownership before or after
- Add explicit org-scoped versions for sensitive operations

```elixir
# Example: Add org-scoped getter alongside existing
def get_workflow!(%Organization{} = org, id) do
  Workflow
  |> where([w], w.id == ^id and w.organization_id == ^org.id)
  |> Repo.one!()
end
```

**Option B: prepare_query Callback (For automatic enforcement)**
```elixir
# Source: https://hexdocs.pm/ecto/multi-tenancy-with-foreign-keys.html
defmodule Agentic.Repo do
  use Ecto.Repo, otp_app: :agentic, adapter: Ecto.Adapters.Postgres

  @impl true
  def prepare_query(_operation, query, opts) do
    cond do
      opts[:skip_org_id] || opts[:schema_migration] || opts[:preload] ->
        {query, opts}

      org_id = opts[:org_id] ->
        {Ecto.Query.where(query, org_id: ^org_id), opts}

      true ->
        raise "Expected org_id or skip_org_id option to be set"
    end
  end

  @impl true
  def default_options(_operation) do
    [org_id: Process.get(:current_org_id)]
  end
end
```

**Recommendation:** For Phase 1, use Option A (audit and fix callers) since it's less invasive to existing code and the codebase is small enough for comprehensive auditing.

### Anti-Patterns to Avoid

- **Silent error swallowing:** Never return empty config on decryption failure
- **Catch-all rescues:** Don't use `rescue _ ->` without logging and re-raising
- **Unscoped ID lookups in sensitive paths:** Every `Repo.get!` in a security context needs org verification
- **Hardcoded config:** The AIPrompt node's hardcoded LLM config is exactly what this phase fixes

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Tenant query enforcement | Custom query wrappers | Ecto `prepare_query/3` | Battle-tested, covers all query paths |
| Expression evaluation for edges | String eval or custom parser | Pattern matching on condition map | Simpler, safer, sufficient for current needs |
| Credential encryption | Custom crypto | Existing `:crypto.crypto_one_time_aead` | Already implemented correctly |
| Error propagation | Custom exception types | Standard `{:error, reason}` tuples | Idiomatic Elixir, works with `with` statements |

**Key insight:** The codebase has correct foundations. Don't replace them; complete and harden them.

## Common Pitfalls

### Pitfall 1: Breaking Existing Callers When Changing Error Returns

**What goes wrong:** Changing `get_config/1` from returning `%{}` to `{:ok, config}` breaks all existing callers.
**Why it happens:** Callers expect the old return type and don't handle tuples.
**How to avoid:**
1. Add new function (`get_config/1` -> `get_config!/1` for raising, keep `get_config/1` for tuples)
2. Update all callers in same PR
3. Use compiler warnings to find missed callsites

**Warning signs:** Runtime crashes from pattern match failures after deployment.

### Pitfall 2: Incomplete Edge Condition Coverage

**What goes wrong:** Edge evaluates to `true` when it should be `false` because condition type isn't handled.
**Why it happens:** New condition types added to UI without backend support.
**How to avoid:**
1. Log unknown condition types
2. Consider failing closed (return false) vs open (return true) based on security needs
3. Test with each condition type defined in the frontend

**Warning signs:** Workflows taking unexpected branches; execution paths that should be conditional always executing.

### Pitfall 3: Missing Org-Scope in Preloads

**What goes wrong:** `Repo.preload(workflow, [:nodes, :edges])` returns nodes/edges from other orgs.
**Why it happens:** Preloads don't automatically scope; foreign key just needs to match.
**How to avoid:**
1. Nodes/edges have `workflow_id` FK, not `organization_id` directly
2. Trust the parent query scoping - if workflow is org-scoped, children are implicitly scoped
3. For cross-table preloads (like credential on agent), add explicit scoping

**Warning signs:** Cross-org data appearing in API responses; security audit failures.

### Pitfall 4: Workflow Executor Doesn't Have Org Context

**What goes wrong:** `WorkflowExecutor` runs as background job without user session, so `Process.get(:current_org_id)` is nil.
**Why it happens:** Oban workers start fresh processes without session context.
**How to avoid:**
1. Pass org_id explicitly in job args
2. Load workflow, verify it exists, use workflow's org_id for subsequent queries
3. Don't rely on process dictionary in workers

**Warning signs:** "Expected org_id option" errors in Oban worker logs.

## Code Examples

Verified patterns from codebase and official sources:

### Credential Error Handling (Fix for SEC-02)
```elixir
# Source: lib/agentic/credentials.ex - modified pattern
# Current broken code: returns %{} on error
# Fixed code: returns explicit error tuple

defmodule Agentic.CredentialError do
  defexception [:reason, :message]

  def exception(opts) do
    reason = Keyword.fetch!(opts, :reason)
    message = case reason do
      :decryption_failed -> "Failed to decrypt credential config"
      :no_config -> "Credential has no config"
      :invalid_credential -> "Invalid credential structure"
      {:decryption_failed, detail} -> "Decryption failed: #{inspect(detail)}"
    end
    %__MODULE__{reason: reason, message: message}
  end
end

def get_config(%Credential{config: encrypted_config}) when is_binary(encrypted_config) do
  case decrypt_config(encrypted_config) do
    {:ok, config} -> {:ok, config}
    {:error, reason} ->
      Logger.error("Credential decryption failed: #{inspect(reason)}")
      {:error, {:decryption_failed, reason}}
  end
end

def get_config(%Credential{config: nil}), do: {:error, :no_config}
def get_config(_), do: {:error, :invalid_credential}

def get_config!(%Credential{} = credential) do
  case get_config(credential) do
    {:ok, config} -> config
    {:error, reason} -> raise Agentic.CredentialError, reason: reason
  end
end
```

### AIPrompt Using Credential System (Fix for NODE-08)
```elixir
# Source: lib/agentic/executions/node_processors/ai_prompt.ex - fixed pattern
# Current broken code: hardcoded LM Studio config
# Fixed code: loads credential from node config

@impl true
def execute(node, context) do
  config = node.config

  prompt_template = config["prompt"] || config[:prompt] || ""
  model = config["model"] || config[:model] || "gpt-4o-mini"
  temperature = config["temperature"] || config[:temperature] || 0.7
  credential_id = config["credential_id"] || config[:credential_id]

  # Render the prompt with context variables
  prompt = render_template(prompt_template, context)
  messages = [%{role: "user", content: prompt}]

  # Build config from credential or fallback to local
  with {:ok, llm_config} <- build_llm_config(credential_id, model) do
    case LLM.chat_with_config(llm_config.provider, llm_config, messages, temperature: temperature) do
      {:ok, response} ->
        {:ok, %{response: response.content}}

      {:error, reason} ->
        {:error, reason}
    end
  end
end

defp build_llm_config(nil, model) do
  # No credential - use local LM Studio (development only)
  {:ok, %{
    provider: "openai_compatible",
    api_key: "lm-studio",
    base_url: "http://localhost:1234/v1",
    model: model
  }}
end

defp build_llm_config(credential_id, model) do
  credential = Agentic.Credentials.get_credential!(credential_id)

  case Agentic.Credentials.get_config(credential) do
    {:ok, config} ->
      {:ok, %{
        provider: credential.provider,
        api_key: config["api_key"],
        base_url: config["base_url"],
        model: model
      }}

    {:error, reason} ->
      {:error, {:credential_error, reason}}
  end
end
```

### Org-Scoped Getter Pattern (For SEC-01 Audit)
```elixir
# Source: Pattern from hexdocs.pm/ecto/multi-tenancy-with-foreign-keys.html
# Add org-scoped versions of sensitive getters

# In lib/agentic/workflows.ex
def get_workflow!(%Organization{} = org, id) do
  Workflow
  |> where([w], w.id == ^id and w.organization_id == ^org.id)
  |> Repo.one!()
end

# In lib/agentic/credentials.ex
def get_credential!(%Organization{} = org, id) do
  Credential
  |> where([c], c.id == ^id and c.organization_id == ^org.id)
  |> Repo.one!()
end

# Usage in workflow executor - pass org from execution
defp run_workflow(execution) do
  workflow = Workflows.get_workflow!(execution.organization, execution.workflow_id)
  # ... rest of execution
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Silent error fallbacks | Explicit error tuples | Always best practice | Prevents silent security failures |
| ID-only getters | Org-scoped getters | Ecto 3.x tenant docs | Prevents cross-tenant access |
| Hardcoded LLM config | Credential system | Phase 1 requirement | Enables provider switching |

**Deprecated/outdated:**
- Silent `rescue _ -> %{}` patterns: Replace with explicit error handling
- Global ID lookups for tenant resources: Replace with org-scoped versions

## Open Questions

Things that couldn't be fully resolved:

1. **Backward Compatibility for get_config Callers**
   - What we know: Changing return type will break callers
   - What's unclear: Exhaustive list of all call sites
   - Recommendation: Use `grep -r "get_config" lib/` to audit, fix all in same PR

2. **Edge Condition UI Types**
   - What we know: Current code handles `output_equals` and `output_truthy`
   - What's unclear: What condition types does the frontend send?
   - Recommendation: Check `node_types.ex` and builder component for edge config schema

3. **Org-Scoping in Oban Workers**
   - What we know: Workers don't have session context
   - What's unclear: How to propagate org context through job args consistently
   - Recommendation: WorkflowExecution already has `organization_id` - use that

## Sources

### Primary (HIGH confidence)
- [Ecto Multi-tenancy with Foreign Keys](https://hexdocs.pm/ecto/multi-tenancy-with-foreign-keys.html) - prepare_query pattern
- [Elixir School - Error Handling](https://elixirschool.com/en/lessons/intermediate/error_handling) - error tuple conventions
- Codebase files: `lib/agentic/credentials.ex`, `lib/agentic/workers/workflow_executor.ex`, `lib/agentic/executions/node_processors/`

### Secondary (MEDIUM confidence)
- [Keathley - Good and Bad Elixir](https://keathley.io/blog/good-and-bad-elixir.html) - error handling philosophy
- [Stephen Bussey - Verifying Queries with prepare_query](https://stephenbussey.com/2019/12/30/verifying-queries-with-ecto-s-prepare-query.html) - practical implementation
- [Elixir Forum Multi-tenancy Discussion](https://elixirforum.com/t/implementing-multi-tenancy-in-phoenix-1-8-single-vs-multi-organization-approaches/70301) - current practices

### Tertiary (LOW confidence)
- [EctoTenancyEnforcer](https://github.com/sb8244/ecto_tenancy_enforcer) - alternative library if prepare_query insufficient

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - no new dependencies needed, existing patterns sufficient
- Architecture: HIGH - patterns verified against Ecto docs and existing codebase
- Pitfalls: HIGH - derived from codebase analysis and CONCERNS.md

**Research date:** 2026-01-22
**Valid until:** 60 days (patterns are stable; Elixir/Ecto conventions well-established)

---

*Phase 1 research complete. Planner can now create implementation tasks.*
