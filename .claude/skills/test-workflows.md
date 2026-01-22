# Testing Workflows Skill

This skill documents how to test automation workflows in the Agentic application.

## Quick Reference

### Run Seeds (Reset Test Data)
```bash
mix run priv/repo/seeds.exs
```

### Start Server
```bash
mix phx.server
```

### Test Webhook Endpoints

**High Score Lead (triggers enrichment path):**
```bash
curl -s -X POST "http://localhost:4000/api/webhooks/trigger/test_lead_qualification_webhook_token" \
  -H "Content-Type: application/json" \
  -d '{"name": "John Doe", "email": "john@example.com", "score": 75}'
```

**Low Score Lead (triggers transform path):**
```bash
curl -s -X POST "http://localhost:4000/api/webhooks/trigger/test_lead_qualification_webhook_token" \
  -H "Content-Type: application/json" \
  -d '{"name": "Jane Doe", "email": "jane@example.com", "score": 30}'
```

### Check Execution Results
```bash
mix run -e '
alias Agentic.Repo
alias Agentic.Executions.WorkflowExecution
import Ecto.Query

executions = Repo.all(
  from e in WorkflowExecution,
  order_by: [desc: e.inserted_at],
  limit: 5,
  preload: [:node_executions]
)

for exec <- executions do
  IO.puts("\nExecution: #{exec.id}")
  IO.puts("Status: #{exec.status}")
  IO.puts("Trigger: #{inspect(exec.trigger_data)}")
  IO.puts("Error: #{exec.error || "none"}")
  IO.puts("Nodes executed: #{length(exec.node_executions)}")
end
'
```

---

## Test Data Overview

### Test User Credentials
- **Email:** `test@example.com`
- **Password:** `testpassword123`
- **Organization:** Test Organization

### Test Workflow: Lead Qualification Bot

**Flow:**
```
[Webhook] → [Condition: score >= 50?]
                    ↓
           ┌───────┴───────┐
          Yes              No
           ↓                ↓
    [HTTP Enrich]   [Transform: Low Priority]
           ↓                ↓
           └───────┬───────┘
                   ↓
           [AI Assistant]
                   ↓
         [Transform: Format]
```

**Nodes:**
1. `trigger_webhook` - Receives lead JSON
2. `condition` - Checks if score >= 50
3. `http_request` - GET https://jsonplaceholder.typicode.com/users/1
4. `transform_data` - Marks low priority leads
5. `ai_assistant` - Generates summary (requires LM Studio)
6. `transform_data` - Formats final output

---

## Writing New Test Workflows

### Guidelines

1. **Use Deterministic Webhook Tokens**
   ```elixir
   Workflows.create_trigger(workflow, %{
     type: "webhook",
     webhook_token: "descriptive_test_token_name",  # Don't auto-generate
     enabled: true
   })
   ```

2. **Clean Up Before Re-seeding**
   ```elixir
   case Repo.get_by(Workflow, organization_id: org.id, name: "My Workflow") do
     nil -> :ok
     existing -> Repo.delete!(existing)
   end
   ```

3. **Use Valid Node Types**

   Check `lib/agentic/workflows/node_types.ex` for valid types:

   | Category | Types |
   |----------|-------|
   | Triggers | `trigger_webhook`, `trigger_schedule`, `trigger_whatsapp`, `trigger_email` |
   | AI | `ai_prompt`, `ai_assistant`, `ai_extract`, `ai_classify` |
   | Logic | `condition`, `switch`, `loop`, `delay`, `filter` |
   | Transform | `transform_data`, `code`, `parse_json`, `extract_text`, `merge` |
   | Actions | `http_request`, `send_whatsapp`, `send_email`, `store_data`, `respond` |

4. **Edge Configuration for Conditions**
   ```elixir
   # True branch
   Workflows.create_edge(workflow, %{
     source_node_id: condition_node.id,
     target_node_id: true_path_node.id,
     source_handle: "true",
     target_handle: "input",
     condition: %{"branch" => "true"}
   })

   # False branch
   Workflows.create_edge(workflow, %{
     source_node_id: condition_node.id,
     target_node_id: false_path_node.id,
     source_handle: "false",
     target_handle: "input",
     condition: %{"branch" => "false"}
   })
   ```

5. **Seed File Location**
   - Create in `priv/repo/seeds/`
   - Include in `priv/repo/seeds.exs`:
     ```elixir
     Code.require_file("seeds/my_workflow.exs", __DIR__)
     ```

### Seed File Template

```elixir
# priv/repo/seeds/my_workflow.exs

alias Agentic.Repo
alias Agentic.Accounts
alias Agentic.Accounts.User
alias Agentic.Workflows
alias Agentic.Workflows.Workflow

IO.puts("Creating My Test Workflow...")

# Get or create test user/org
user = Repo.get_by!(User, email: "test@example.com")
org = Accounts.get_organization_by_slug("test-organization")

# Clean existing
case Repo.get_by(Workflow, organization_id: org.id, name: "My Workflow") do
  nil -> :ok
  existing -> Repo.delete!(existing)
end

# Create workflow
{:ok, workflow} = Workflows.create_workflow(org, %{
  name: "My Workflow",
  description: "Description here",
  status: "active"
})

# Create nodes
{:ok, trigger_node} = Workflows.create_node(workflow, %{
  type: "trigger_webhook",
  name: "Trigger",
  position_x: 100.0,
  position_y: 100.0,
  config: %{"method" => "POST"}
})

# ... more nodes

# Create edges
{:ok, _edge} = Workflows.create_edge(workflow, %{
  source_node_id: trigger_node.id,
  target_node_id: next_node.id,
  source_handle: "output",
  target_handle: "input"
})

# Create trigger with deterministic token
{:ok, trigger} = Workflows.create_trigger(workflow, %{
  type: "webhook",
  webhook_token: "my_workflow_test_token",
  enabled: true
})

IO.puts("Done! Test with:")
IO.puts("curl -X POST http://localhost:4000/api/webhooks/trigger/my_workflow_test_token \\")
IO.puts("  -H 'Content-Type: application/json' -d '{\"key\": \"value\"}'")
```

---

## Verifying Executions

### Expected Behavior

| Test Case | Condition Result | Path Taken | HTTP Request |
|-----------|-----------------|------------|--------------|
| score: 75 | `result: true` | Enrich Lead | Yes |
| score: 50 | `result: true` | Enrich Lead | Yes |
| score: 49 | `result: false` | Mark Low Priority | No |
| score: 30 | `result: false` | Mark Low Priority | No |

### Check Node Execution Details
```bash
mix run -e '
alias Agentic.Repo
alias Agentic.Executions.{WorkflowExecution, NodeExecution}
alias Agentic.Workflows.Node
import Ecto.Query

exec_id = "YOUR_EXECUTION_ID"
execution = Repo.get!(WorkflowExecution, exec_id) |> Repo.preload(:node_executions)

for ne <- execution.node_executions do
  node = Repo.get!(Node, ne.node_id)
  IO.puts("\n#{node.name} (#{node.type})")
  IO.puts("  Status: #{ne.status}")
  IO.puts("  Input: #{inspect(ne.input, limit: 100)}")
  IO.puts("  Output: #{inspect(ne.output, limit: 100)}")
end
'
```

---

## Troubleshooting

### Webhook Returns 404
- Check trigger exists: `Repo.get_by(Trigger, webhook_token: "your_token")`
- Ensure workflow status is "active"
- Ensure trigger is enabled

### Execution Status "failed"
- Check `execution.error` field
- Check individual `node_execution.error` fields
- Verify external APIs are reachable

### AI Node Fails
- LM Studio must be running at `http://localhost:1234`
- Check credential configuration
- Verify agent exists and is enabled

### Node Type Invalid
- Check `Agentic.Workflows.NodeTypes.types()` for valid types
- Common mistake: `llm_chat` should be `ai_assistant`
