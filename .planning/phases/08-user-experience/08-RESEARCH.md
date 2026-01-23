# Phase 8: User Experience - Research

**Researched:** 2026-01-23
**Domain:** Phoenix LiveView UX, Form Components, Versioning, Testing
**Confidence:** HIGH

## Summary

This phase focuses on four UX areas: enhanced node configuration UI, workflow template library, workflow testing, and version history with diff. The existing codebase uses Phoenix LiveView 1.1 with daisyUI/Tailwind CSS and a custom vanilla JS flow canvas. The current `NodeConfigComponent` is functional but basic - it renders fields dynamically from `NodeTypes.config_schema` but lacks grouping, templates, validation summaries, and variable pickers.

The research confirms standard approaches for each requirement: LiveView's built-in form validation with changesets for real-time validation, daisyUI's collapse/accordion and timeline components for UI structure, `json_diff_ex` or manual map diffing for version comparison, and pattern-based dry-run execution by flagging context. No major external libraries are required beyond what's already in the stack.

**Primary recommendation:** Build incrementally on existing LiveView components using daisyUI primitives. Use Ecto changesets for validation, custom context modules for templates/versions/test cases, and enhance the executor with a `dry_run` flag rather than complex mocking infrastructure.

## Standard Stack

The established libraries/tools for this domain:

### Core (Already in Project)
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Phoenix LiveView | 1.1.x | Real-time UI | Already used, handles form validation natively |
| daisyUI | 5.x | UI components | Already configured, has accordion/timeline/collapse |
| Tailwind CSS | 4.x | Styling | Already configured |
| Ecto | 3.13.x | Data/validation | Changesets provide validation framework |
| Jason | 1.2.x | JSON encoding | Already used for config serialization |

### Supporting (To Add)
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| json_diff_ex | ~> 0.6 | JSON diffing | Version history diff view - provides structural diff output |
| live_select | ~> 1.4 | Searchable dropdowns | Variable picker - type-ahead selection from upstream nodes |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| json_diff_ex | Manual map comparison | json_diff_ex handles nested structures and arrays better |
| live_select | Custom JS hook | live_select is battle-tested, handles edge cases |
| Monaco Editor | Basic textarea | Monaco adds ~2MB bundle size, overkill for JSON input |

**Installation:**
```bash
# Add to mix.exs deps
{:json_diff_ex, "~> 0.6"},
{:live_select, "~> 1.4"}
```

## Architecture Patterns

### Recommended Project Structure
```
lib/agentic/
  workflows/
    workflow.ex              # Add version snapshot logic
    workflow_version.ex      # NEW: Version snapshots schema
    workflow_template.ex     # NEW: Template definition schema
    test_case.ex            # NEW: Saved test cases schema
    node_config_templates.ex # NEW: Pre-filled config templates

lib/agentic_web/live/workflow_live/
  builder.ex                 # Existing - add test panel integration
  node_config_component.ex   # ENHANCE: Grouped sections, templates, validation
  variable_picker_component.ex  # NEW: Upstream variable browser
  test_panel_component.ex    # NEW: Test input/output display
  version_history_component.ex  # NEW: Timeline with diff
  template_browser_live.ex   # NEW: Template library page
```

### Pattern 1: Grouped Form Sections with Collapsible Accordions
**What:** Organize node config fields into logical collapsible sections
**When to use:** Node types with 4+ configuration fields
**Example:**
```elixir
# In NodeConfigComponent - using daisyUI collapse
defp group_fields(config_schema) do
  config_schema
  |> Enum.group_by(fn {_key, field} ->
    field[:group] || :basic
  end)
  |> Enum.sort_by(fn {group, _} ->
    Enum.find_index([:basic, :model, :advanced, :error_handling], &(&1 == group)) || 99
  end)
end

# In template - daisyUI accordion pattern
~H"""
<div class="join join-vertical w-full">
  <%= for {group_name, fields} <- @grouped_fields do %>
    <div class="collapse collapse-arrow join-item border border-base-300">
      <input type="radio" name="config-accordion" checked={group_name == :basic} />
      <div class="collapse-title font-medium">
        <%= format_group_name(group_name) %>
      </div>
      <div class="collapse-content">
        <%= for {key, field_config} <- fields do %>
          <.config_field key={key} config={field_config} value={@config[key]} errors={@errors[key]} />
        <% end %>
      </div>
    </div>
  <% end %>
</div>
"""
```

### Pattern 2: Pre-filled Config Templates
**What:** Dropdown of common configurations that populate fields
**When to use:** Nodes with common use cases (AI models, integrations)
**Example:**
```elixir
# lib/agentic/workflows/node_config_templates.ex
defmodule Agentic.Workflows.NodeConfigTemplates do
  @templates %{
    "ai_prompt" => [
      %{
        id: "gpt4_analysis",
        name: "GPT-4 Analysis",
        description: "Analyze text with GPT-4o",
        config: %{
          model: "gpt-4o",
          temperature: 0.3,
          prompt: "Analyze the following and provide insights:\n\n{{input}}"
        }
      },
      %{
        id: "claude_creative",
        name: "Claude Creative Writing",
        description: "Generate creative content with Claude",
        config: %{
          model: "claude-3-sonnet",
          temperature: 0.9,
          prompt: "Write a creative response to:\n\n{{input}}"
        }
      }
    ],
    "send_whatsapp" => [
      %{
        id: "simple_reply",
        name: "Simple Reply",
        description: "Reply to incoming message",
        config: %{
          to: "{{from}}",
          message_type: "Text",
          message: "Thank you for your message. We'll get back to you shortly."
        }
      }
    ]
  }

  def for_node_type(type), do: Map.get(@templates, type, [])
end
```

### Pattern 3: Variable Picker with Upstream Node Context
**What:** Browse available variables from nodes that execute before current node
**When to use:** Any field that accepts `{{variable}}` syntax
**Example:**
```elixir
# Compute upstream variables in builder.ex
defp compute_upstream_variables(workflow, node_id) do
  # Build DAG from edges
  # Find all nodes reachable backwards from node_id
  # For each upstream node, extract its outputs based on type
  upstream_nodes = get_upstream_nodes(workflow.nodes, workflow.edges, node_id)

  Enum.flat_map(upstream_nodes, fn node ->
    node_def = NodeTypes.get(node.type)
    outputs = node_def[:outputs] || []

    Enum.map(outputs, fn output ->
      %{
        path: "#{node.name}.#{output}",
        node_name: node.name,
        node_type: node.type,
        output_name: output
      }
    end)
  end)
end
```

### Pattern 4: Workflow Version Snapshots
**What:** Store complete workflow state at save points
**When to use:** On publish, on manual save, before restore
**Example:**
```elixir
# Schema for workflow versions
schema "workflow_versions" do
  field :version_number, :integer
  field :snapshot, :map  # Full workflow + nodes + edges as JSON
  field :change_summary, :string
  field :created_by, :binary_id
  belongs_to :workflow, Workflow
  timestamps()
end

# Creating a version snapshot
def create_version_snapshot(workflow, opts \\ []) do
  workflow = Repo.preload(workflow, [:nodes, :edges])

  snapshot = %{
    workflow: Map.take(workflow, [:name, :description, :status, :settings]),
    nodes: Enum.map(workflow.nodes, &Map.take(&1, [:id, :type, :name, :position_x, :position_y, :config])),
    edges: Enum.map(workflow.edges, &Map.take(&1, [:id, :source_node_id, :target_node_id, :source_handle, :target_handle, :label]))
  }

  %WorkflowVersion{
    workflow_id: workflow.id,
    version_number: (opts[:version_number] || workflow.version),
    snapshot: snapshot,
    change_summary: opts[:summary] || "Version #{workflow.version}"
  }
  |> Repo.insert()
end
```

### Pattern 5: Dry Run Execution Mode
**What:** Execute workflow but skip actual external calls
**When to use:** Testing with sample data
**Example:**
```elixir
# In workflow executor - check for dry_run flag in context
def execute_node(node, context) do
  dry_run? = Map.get(context, :dry_run, false)

  case node.type do
    "send_whatsapp" when dry_run? ->
      # Return simulated success without sending
      {:ok, %{
        simulated: true,
        would_send_to: interpolate(node.config["to"], context),
        message_preview: interpolate(node.config["message"], context)
      }}

    "http_request" when dry_run? ->
      {:ok, %{
        simulated: true,
        would_call: interpolate(node.config["url"], context),
        method: node.config["method"]
      }}

    _ ->
      # Normal execution
      process_node(node, context)
  end
end
```

### Anti-Patterns to Avoid
- **Deep nesting of LiveComponents:** Keep component hierarchy flat (max 2 levels deep)
- **Storing diffs instead of snapshots:** Store full snapshots - computing diffs at query time is expensive
- **Client-side validation only:** Always validate on server via changesets
- **Inline config templates in HEEx:** Keep templates in separate module for maintainability

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| JSON structural diff | String diff or manual comparison | json_diff_ex | Handles nested objects, arrays, type changes correctly |
| Searchable dropdown | Custom JS autocomplete | live_select | Keyboard navigation, accessibility, LiveView integration |
| Collapsible sections | Custom JS toggle | daisyUI collapse | Already styled, works with radio inputs for accordion |
| Timeline UI | Custom flexbox layout | daisyUI timeline | Consistent styling, responsive, semantic markup |
| Form validation | Manual error tracking | Ecto changesets | Validation rules centralized, error formatting built-in |
| Real-time updates | Polling | Phoenix PubSub | Already in use, efficient diff-based updates |

**Key insight:** daisyUI provides most UI primitives needed. The complexity is in the LiveView logic, not the styling.

## Common Pitfalls

### Pitfall 1: Form Validation Timing
**What goes wrong:** Validation errors show immediately on first keystroke, annoying users
**Why it happens:** phx-change fires on every input change by default
**How to avoid:** Use `phx-debounce` for text inputs, validate on blur for critical fields
**Warning signs:** Users complain about "aggressive" error messages
```elixir
# Good: Debounce text input validation
<input phx-debounce="300" phx-change="validate" ... />

# Also good: Validate on blur instead of change for some fields
<input phx-blur="validate_field" data-field="url" ... />
```

### Pitfall 2: Version History Storage Bloat
**What goes wrong:** Database grows rapidly with frequent saves
**Why it happens:** Storing full snapshots for every change
**How to avoid:** Only create versions on explicit save/publish, implement retention policy
**Warning signs:** Versions table larger than main workflow tables
```elixir
# Good: Limit stored versions
def create_version_snapshot(workflow, opts) do
  # Delete old versions beyond limit
  delete_old_versions(workflow.id, keep: 50)
  # Then create new version
  # ...
end
```

### Pitfall 3: Variable Picker Performance
**What goes wrong:** Slow rendering when workflow has many nodes
**Why it happens:** Computing upstream nodes on every render
**How to avoid:** Cache upstream computation in assigns, invalidate on edge changes
**Warning signs:** Noticeable delay when opening variable picker
```elixir
# Cache in socket assigns
def handle_info({:edge_created, _edge}, socket) do
  # Invalidate cached upstream variables
  {:noreply, assign(socket, :upstream_cache, nil)}
end
```

### Pitfall 4: Template Cloning ID Conflicts
**What goes wrong:** Cloned workflow has duplicate IDs, edges reference wrong nodes
**Why it happens:** Copy-pasting node/edge IDs instead of generating new ones
**How to avoid:** Generate new UUIDs for all entities, maintain ID mapping for edge rewiring
**Warning signs:** Cloned workflows have broken connections
```elixir
# Correct: Remap IDs when cloning
def clone_workflow(workflow) do
  workflow = Repo.preload(workflow, [:nodes, :edges])

  # Generate new IDs and build mapping
  node_id_map = workflow.nodes
    |> Enum.map(fn node -> {node.id, Ecto.UUID.generate()} end)
    |> Map.new()

  # Clone nodes with new IDs
  # Clone edges with remapped source/target IDs
end
```

### Pitfall 5: Dry Run Inconsistency
**What goes wrong:** Dry run succeeds but real execution fails
**Why it happens:** Dry run skips validation that real execution performs
**How to avoid:** Run all validation steps, only skip the actual external call
**Warning signs:** "Test passed but workflow failed in production"
```elixir
# Good: Validate even in dry run
def execute_send_whatsapp(node, context) do
  # Always validate config
  with :ok <- validate_phone_number(context.to),
       :ok <- validate_message_length(context.message) do

    if context[:dry_run] do
      {:ok, %{simulated: true, ...}}
    else
      actually_send_message(...)
    end
  end
end
```

## Code Examples

### Real-time Validation with Error Summary
```elixir
# In NodeConfigComponent
@impl true
def handle_event("validate", %{"config" => config_params}, socket) do
  changeset =
    socket.assigns.config
    |> validate_node_config(socket.assigns.node.type, config_params)
    |> Map.put(:action, :validate)

  errors = collect_all_errors(changeset)

  {:noreply,
   socket
   |> assign(:changeset, changeset)
   |> assign(:errors, errors)
   |> assign(:has_errors, errors != [])}
end

defp collect_all_errors(changeset) do
  changeset.errors
  |> Enum.map(fn {field, {msg, opts}} ->
    %{field: field, message: translate_error({msg, opts})}
  end)
end
```

### DaisyUI Timeline for Version History
```elixir
~H"""
<ul class="timeline timeline-vertical">
  <%= for {version, idx} <- Enum.with_index(@versions) do %>
    <li>
      <hr :if={idx > 0} />
      <div class="timeline-start text-xs text-base-content/60">
        <%= format_datetime(version.inserted_at) %>
      </div>
      <div class="timeline-middle">
        <.icon name="hero-check-circle" class="w-5 h-5 text-primary" />
      </div>
      <div class="timeline-end timeline-box">
        <div class="font-medium">v<%= version.version_number %></div>
        <div class="text-sm text-base-content/70"><%= version.change_summary %></div>
        <div class="mt-2 flex gap-2">
          <button phx-click="view_version" phx-value-id={version.id} class="btn btn-xs">
            View
          </button>
          <button phx-click="restore_version" phx-value-id={version.id} class="btn btn-xs btn-outline">
            Restore
          </button>
        </div>
      </div>
      <hr :if={idx < length(@versions) - 1} />
    </li>
  <% end %>
</ul>
"""
```

### JSON Diff Display
```elixir
# Using json_diff_ex
def compute_diff(old_snapshot, new_snapshot) do
  JsonDiffEx.diff(old_snapshot, new_snapshot)
end

# Render diff as human-readable changes
defp render_diff_item({key, %{"_t" => "a"} = array_diff}) do
  # Array modification
  changes = for {k, v} <- array_diff, k != "_t" do
    case {k, v} do
      {<<"_", _::binary>>, [_, 0, 0]} -> {:removed, "Item removed"}
      {_, [value]} -> {:added, "Item added: #{inspect(value)}"}
      _ -> {:modified, "Item changed"}
    end
  end
  %{field: key, type: :array, changes: changes}
end

defp render_diff_item({key, [old_val, new_val]}) do
  %{field: key, type: :changed, old: old_val, new: new_val}
end

defp render_diff_item({key, [value]}) do
  %{field: key, type: :added, value: value}
end
```

### Test Panel with Step-by-Step Results
```elixir
defmodule AgenticWeb.WorkflowLive.TestPanelComponent do
  use AgenticWeb, :live_component

  @impl true
  def render(assigns) do
    ~H"""
    <div class="p-4 border-l border-base-300 bg-base-200 h-full overflow-y-auto">
      <h3 class="font-semibold mb-4">Test Workflow</h3>

      <!-- Test Input -->
      <div class="mb-4">
        <label class="label">Test Input (JSON)</label>
        <textarea
          phx-target={@myself}
          phx-change="update_input"
          class="textarea textarea-bordered w-full font-mono text-sm"
          rows="6"
        ><%= @test_input %></textarea>
      </div>

      <!-- Execution Mode Toggle -->
      <div class="form-control mb-4">
        <label class="label cursor-pointer">
          <span class="label-text">Dry Run (simulate external calls)</span>
          <input
            type="checkbox"
            class="toggle toggle-primary"
            checked={@dry_run}
            phx-click="toggle_dry_run"
            phx-target={@myself}
          />
        </label>
      </div>

      <!-- Run Button -->
      <button
        phx-click="run_test"
        phx-target={@myself}
        class="btn btn-primary w-full mb-4"
        disabled={@running}
      >
        <%= if @running, do: "Running...", else: "Run Test" %>
      </button>

      <!-- Results -->
      <%= if @results do %>
        <div class="divider">Results</div>
        <div class="space-y-2">
          <%= for result <- @results do %>
            <div class={"collapse collapse-arrow border #{status_border(result.status)}"}>
              <input type="checkbox" />
              <div class="collapse-title flex items-center gap-2">
                <.status_badge status={result.status} />
                <span class="font-medium"><%= result.node_name %></span>
              </div>
              <div class="collapse-content">
                <pre class="text-xs bg-base-300 p-2 rounded overflow-x-auto">
                  <%= Jason.encode!(result.output, pretty: true) %>
                </pre>
              </div>
            </div>
          <% end %>
        </div>
      <% end %>
    </div>
    """
  end
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Server-rendered forms | LiveView real-time validation | LiveView 0.15+ | No page reloads for validation |
| jQuery UI components | daisyUI + Tailwind | 2023+ | Smaller bundle, better DX |
| Separate version table per entity | JSON snapshots | Standard pattern | Simpler schema, easier restoration |
| Mocking external services | Dry run flag in executor | N/A | Simpler, more accurate testing |

**Deprecated/outdated:**
- `Phoenix.HTML.Form.error_tag/2`: Use custom error rendering with `used_input?` check
- Manual PubSub setup: Phoenix 1.7+ includes PubSub in default stack

## Open Questions

Things that couldn't be fully resolved:

1. **Template seeding strategy**
   - What we know: Need 10+ templates across categories
   - What's unclear: Whether to hardcode in module or store in database
   - Recommendation: Start with module (faster), migrate to DB if user-created templates needed

2. **Version retention policy**
   - What we know: Unlimited versions will cause storage issues
   - What's unclear: Optimal retention number/time
   - Recommendation: Keep 50 most recent versions, implement configurable policy

3. **Dry run fidelity**
   - What we know: Some nodes are hard to simulate (MCP tools, webhooks)
   - What's unclear: How far to go with simulation
   - Recommendation: Return structured "would execute" response, don't try to mock responses

## Sources

### Primary (HIGH confidence)
- Phoenix LiveView 1.1 form bindings - [hexdocs.pm/phoenix_live_view/form-bindings](https://hexdocs.pm/phoenix_live_view/form-bindings.html)
- daisyUI components - [daisyui.com/components](https://daisyui.com/components/)
- Existing codebase analysis - `lib/agentic_web/live/workflow_live/`

### Secondary (MEDIUM confidence)
- json_diff_ex library - [hexdocs.pm/json_diff_ex](https://hexdocs.pm/json_diff_ex/)
- live_select library - [github.com/maxmarcon/live_select](https://github.com/maxmarcon/live_select)
- PaperTrail versioning patterns - [github.com/izelnakri/paper_trail](https://github.com/izelnakri/paper_trail)
- n8n workflow templates - [n8n.io/workflows](https://n8n.io/workflows/)

### Tertiary (LOW confidence)
- LiveMonacoEditor - considered but likely overkill for JSON editing
- Complex mocking frameworks - unnecessary given dry-run pattern

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - all libraries already in project or well-documented
- Architecture: HIGH - patterns align with existing codebase conventions
- Pitfalls: HIGH - verified against common issues in similar implementations

**Research date:** 2026-01-23
**Valid until:** 2026-02-23 (30 days - stable domain)
