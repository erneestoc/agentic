# Phase 2: Core Control Nodes - Research

**Researched:** 2026-01-23
**Domain:** Workflow Control Flow Nodes (Loop, Switch, Parse JSON, Merge)
**Confidence:** MEDIUM

## Summary

This phase implements four control flow node processors: Loop, Switch, Parse JSON, and Merge. Research focused on identifying the best Elixir libraries for JSONPath parsing and expression evaluation, understanding patterns for workflow control flow in the existing codebase, and documenting implementation strategies for each node type.

The existing codebase follows a clear pattern: node processors implement a `Behaviour` callback with `execute/2` returning `{:ok, output}`, `{:error, reason}`, or `:skip`. The workflow executor traverses the node graph, merging each node's output into the execution context under the node's ID key. Control flow nodes (like the existing Condition processor) already demonstrate patterns for expression evaluation and conditional routing.

**Primary recommendation:** Implement all four nodes following the existing `NodeProcessors.Behaviour` pattern. Use `ExJSONPath` (0.9.0) for JSONPath queries in Parse JSON node. Build a simple expression evaluator module extending the existing Condition processor patterns for Switch node expressions. Loop and Merge nodes require changes to the workflow executor to handle iteration and branch synchronization.

## Standard Stack

The established libraries/tools for this domain:

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| ExJSONPath | 0.9.0 | JSONPath expression evaluation | Mature (210K downloads), zero dependencies, supports filter expressions `$[?(@.v > 1)]` |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| Jason | ~> 1.2 | JSON parsing | Already in project, use for initial JSON string parsing |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| ExJSONPath | jsonpath_ex | Newer (Dec 2024), only 3K downloads, less battle-tested |
| Custom expression eval | ex_pression | Full library but adds deps (xpeg2), may be overkill for switch conditions |

**Installation:**
```bash
mix deps.get  # ExJSONPath
```

Add to mix.exs:
```elixir
{:exjsonpath, "~> 0.9.0"}
```

## Architecture Patterns

### Recommended Project Structure
```
lib/agentic/executions/node_processors/
├── behaviour.ex         # Existing - defines execute/2 callback
├── loop.ex              # NEW - Loop node processor
├── switch.ex            # NEW - Switch node processor
├── parse_json.ex        # NEW - Parse JSON node processor
├── merge.ex             # NEW - Merge node processor
└── expression_eval.ex   # NEW - Shared expression evaluation module
```

### Pattern 1: Node Processor Behaviour
**What:** All node processors implement the same callback interface
**When to use:** Every new node type
**Example:**
```elixir
# Source: lib/agentic/executions/node_processors/behaviour.ex (existing)
@callback execute(node :: Node.t(), context :: map()) ::
            {:ok, map()} | {:error, term()} | :skip
```

### Pattern 2: Output Merging in Executor
**What:** Each node's output is merged into context under the node's ID
**When to use:** Understanding how downstream nodes access upstream outputs
**Example:**
```elixir
# Source: lib/agentic/workers/workflow_executor.ex line 92
new_context = Map.merge(context, %{node.id => output})
```

### Pattern 3: Edge Condition Evaluation
**What:** Edges can have conditions that determine if successor nodes execute
**When to use:** Switch node routing (each case becomes an edge condition)
**Example:**
```elixir
# Source: lib/agentic/workers/workflow_executor.ex lines 126-152
defp evaluate_edge_condition(%{condition: condition}, output) when is_map(condition) do
  case condition do
    %{"type" => "output_equals", "handle" => handle, "value" => expected} ->
      get_output_value(output, handle) == expected
    # ... more condition types
  end
end
```

### Pattern 4: Expression Evaluation (Existing)
**What:** Field access via dot notation, comparison operators
**When to use:** Extending for Switch node full expression support
**Example:**
```elixir
# Source: lib/agentic/executions/node_processors/condition.ex lines 37-52
defp evaluate(field_value, "==", value), do: to_string(field_value) == to_string(value)
defp evaluate(field_value, ">", value), do: to_number(field_value) > to_number(value)
defp evaluate(field_value, "contains", value) when is_binary(field_value) do
  String.contains?(field_value, to_string(value))
end
```

### Anti-Patterns to Avoid
- **Mutable loop state:** Don't try to mutate context during iteration; collect results into array
- **Parallel execution in loop:** Decision was sequential; don't spawn tasks for iterations
- **Deep merge in Merge node:** Decision was shallow/flat merge; don't recursively merge nested maps
- **Blocking on single branch in Merge:** Must wait for ALL branches before proceeding

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| JSONPath parsing | Custom path parser | ExJSONPath | Filter expressions `[?(@.price > 10)]` are complex; ExJSONPath handles recursive descent, wildcards, filters |
| JSON parsing | Custom parser | Jason (existing) | Already a dependency, handles all edge cases |
| Field path access | New implementation | Existing `get_field_value/2` | Already in Condition processor, handles dot notation |

**Key insight:** The existing Condition processor already implements most of the expression evaluation needed for Switch. Extend/extract rather than rebuild.

## Common Pitfalls

### Pitfall 1: Loop Modifying Shared Context During Iteration
**What goes wrong:** Each iteration overwrites previous iteration's output in context
**Why it happens:** Treating loop like sequential node execution
**How to avoid:** Collect all iteration outputs into array, only merge final array to context
**Warning signs:** Only last iteration's result visible after loop

### Pitfall 2: Switch Not Handling No-Match Case
**What goes wrong:** Workflow hangs or errors when no case matches
**Why it happens:** Forgetting the default behavior (continue without executing any branch)
**How to avoid:** Explicit handling when zero cases match; per decision, continue to next node
**Warning signs:** Workflow fails on unexpected input values

### Pitfall 3: Merge Node Triggered Before All Branches Complete
**What goes wrong:** Partial merge, missing data from slower branches
**Why it happens:** Merge triggers on first incoming branch instead of waiting
**How to avoid:** Track expected branch count, only merge when all received
**Warning signs:** Intermittent missing data depending on execution timing

### Pitfall 4: Parse JSON Returning Error on Missing Path
**What goes wrong:** Workflow fails when optional data is missing
**Why it happens:** Treating missing JSONPath result as error
**How to avoid:** Per decision, missing paths return `null` not error
**Warning signs:** Workflows break on valid but incomplete JSON

### Pitfall 5: Expression Evaluation Type Coercion
**What goes wrong:** `"10" > "9"` evaluates incorrectly (string comparison: false)
**Why it happens:** Not coercing types before comparison
**How to avoid:** Existing pattern in Condition processor uses `to_number/1` helper
**Warning signs:** Numeric comparisons behave unexpectedly with string values

### Pitfall 6: Loop Magic Variables Not Scoped
**What goes wrong:** `{{loop.item}}` from outer loop bleeds into nested context
**Why it happens:** Injecting loop variables at wrong context level
**How to avoid:** Scope loop variables to iteration context, clean up after loop completes
**Warning signs:** Wrong item value in nested operations

## Code Examples

Verified patterns from existing codebase and official sources:

### JSONPath Evaluation with ExJSONPath
```elixir
# Source: https://github.com/secomind/exjsonpath
# Basic path extraction
{:ok, [value]} = ExJSONPath.eval(data, "$.store.book[0].title")

# Array wildcard - returns all matches
{:ok, titles} = ExJSONPath.eval(data, "$.store.book[*].title")
# => {:ok, ["Title 1", "Title 2", "Title 3"]}

# Filter expression
{:ok, expensive} = ExJSONPath.eval(data, "$.store.book[?(@.price > 20)].title")
# => {:ok, ["The Lord of the Rings"]}

# Handle missing path (returns empty list, not error)
{:ok, []} = ExJSONPath.eval(data, "$.nonexistent.path")
```

### Loop Node Output Collection Pattern
```elixir
# Collect results from sequential iteration
def execute_loop(items, context, downstream_processor) do
  results = Enum.with_index(items)
  |> Enum.reduce_while([], fn {item, index}, acc ->
    # Inject magic variables into iteration context
    iter_context = context
    |> Map.put("loop", %{"item" => item, "index" => index})

    case downstream_processor.(iter_context) do
      {:ok, result} -> {:cont, [result | acc]}
      {:error, reason} -> {:halt, {:error, reason}}  # Fail fast
    end
  end)

  case results do
    {:error, reason} -> {:error, reason}
    results when is_list(results) -> {:ok, %{results: Enum.reverse(results)}}
  end
end
```

### Switch Expression Evaluation (Extending Condition Pattern)
```elixir
# Based on: lib/agentic/executions/node_processors/condition.ex
defmodule Agentic.Executions.ExpressionEval do
  @doc """
  Evaluates an expression against a context value.
  Supports: ==, !=, >, <, >=, <=, contains, regex
  """
  def evaluate(value, "==", expected), do: to_string(value) == to_string(expected)
  def evaluate(value, "!=", expected), do: to_string(value) != to_string(expected)
  def evaluate(value, ">", expected), do: to_number(value) > to_number(expected)
  def evaluate(value, "<", expected), do: to_number(value) < to_number(expected)
  def evaluate(value, ">=", expected), do: to_number(value) >= to_number(expected)
  def evaluate(value, "<=", expected), do: to_number(value) <= to_number(expected)

  def evaluate(value, "contains", substring) when is_binary(value) do
    String.contains?(value, to_string(substring))
  end

  def evaluate(value, "regex", pattern) when is_binary(value) do
    case Regex.compile(pattern) do
      {:ok, regex} -> Regex.match?(regex, value)
      _ -> false
    end
  end

  def evaluate(_, _, _), do: false

  defp to_number(value) when is_number(value), do: value
  defp to_number(value) when is_binary(value) do
    case Float.parse(value) do
      {num, _} -> num
      :error -> 0
    end
  end
  defp to_number(_), do: 0
end
```

### Merge Node Branch Tracking
```elixir
# Track which branches have completed for merge synchronization
defmodule MergeState do
  defstruct [:expected_branches, :received, :outputs]

  def new(branch_count) do
    %__MODULE__{
      expected_branches: branch_count,
      received: MapSet.new(),
      outputs: %{}
    }
  end

  def receive_branch(state, branch_id, output) do
    %{state |
      received: MapSet.put(state.received, branch_id),
      outputs: Map.put(state.outputs, branch_id, output)
    }
  end

  def all_received?(state) do
    MapSet.size(state.received) >= state.expected_branches
  end

  def merge_outputs(state) do
    # Last wins: sort branches by execution order, merge in sequence
    state.outputs
    |> Enum.sort_by(fn {branch_id, _} -> branch_id end)
    |> Enum.reduce(%{}, fn {_id, output}, acc ->
      Map.merge(acc, output)  # Shallow merge, later overwrites
    end)
  end
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| JMESPath | JSONPath | Industry standard | JSONPath more widely known, better for non-developer users |
| Deep recursive merge | Flat/shallow merge | Per user decision | Simpler, predictable conflict resolution |
| Parallel loop execution | Sequential execution | Per user decision | Simpler debugging, predictable ordering |

**Deprecated/outdated:**
- None identified for this phase

## Open Questions

Things that couldn't be fully resolved:

1. **Branch ordering for merge "last wins"**
   - What we know: Need to determine which branch is "later" for conflict resolution
   - What's unclear: Should ordering be by branch definition order in workflow, or by execution completion time?
   - Recommendation: Use edge/branch definition order (stable, predictable) rather than completion time (race condition potential). Track branch index when switch routes to multiple branches.

2. **Loop node executor integration**
   - What we know: Current executor does simple graph traversal with `execute_node_and_successors`
   - What's unclear: How loop interacts with successor nodes - does it execute successors once per iteration, or collect all results then proceed?
   - Recommendation: Based on CONTEXT.md ("execute downstream nodes for each item"), loop should execute the subgraph for each item. This requires the loop processor to orchestrate child execution, not just return output. May need executor changes.

3. **Merge node input detection**
   - What we know: Merge needs to know which branches to wait for
   - What's unclear: How merge node discovers its incoming branches dynamically
   - Recommendation: Merge node should introspect workflow edges to find all edges targeting it, then wait for all source nodes to complete before merging.

## Sources

### Primary (HIGH confidence)
- ExJSONPath GitHub - https://github.com/secomind/exjsonpath - JSONPath API, filter expressions
- Existing codebase - `lib/agentic/executions/node_processors/` - Behaviour pattern, expression evaluation
- Existing codebase - `lib/agentic/workers/workflow_executor.ex` - Graph traversal, edge conditions

### Secondary (MEDIUM confidence)
- ExJSONPath Hex - https://hex.pm/packages/exjsonpath - Version 0.9.0, 210K downloads
- ex_pression docs - https://hexdocs.pm/ex_pression/full_description.html - Expression syntax reference (considered but not selected)
- Elixir Forum - https://elixirforum.com/t/expression-evaluate-user-input-expressions/61126 - Expression evaluation patterns

### Tertiary (LOW confidence)
- Durable workflow engine - https://github.com/wavezync/durable - Parallel/branch patterns reference
- Azure Logic Apps docs - https://learn.microsoft.com/en-us/azure/logic-apps/logic-apps-control-flow-branches - Merge branch concepts

## Metadata

**Confidence breakdown:**
- Standard stack: MEDIUM - ExJSONPath is mature but research couldn't verify full feature list (recursive descent, wildcards)
- Architecture: HIGH - Based on existing codebase patterns, well documented
- Pitfalls: MEDIUM - Based on general workflow engine knowledge, not Elixir-specific issues

**Research date:** 2026-01-23
**Valid until:** 60 days (stable domain, no fast-moving dependencies)
