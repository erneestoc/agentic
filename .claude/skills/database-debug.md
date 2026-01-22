# Skill: Database Debugging and Queries

## When to Use
When the user asks to inspect data, debug issues, check execution results, or query the database directly.

## Quick Reference

### Start IEx with App

```bash
iex -S mix
```

### Common Aliases (paste in IEx)

```elixir
alias Agentic.Repo
alias Agentic.Accounts
alias Agentic.Accounts.{User, Organization}
alias Agentic.Workflows
alias Agentic.Workflows.{Workflow, Node, Edge, Trigger}
alias Agentic.Agents
alias Agentic.Agents.{Agent, Tool, Prompt}
alias Agentic.Conversations
alias Agentic.Conversations.{Conversation, Message}
alias Agentic.Executions
alias Agentic.Executions.{WorkflowExecution, NodeExecution}
alias Agentic.Integrations
alias Agentic.Integrations.Integration
alias Agentic.Credentials
alias Agentic.Credentials.Credential
import Ecto.Query
```

## Common Queries

### Users and Organizations

```elixir
# Get user by email
user = Repo.get_by(User, email: "test@example.com")

# Get user's organizations
orgs = Accounts.list_user_organizations(user)

# Get organization by slug
org = Accounts.get_organization_by_slug("test-organization")

# List organization members
Accounts.list_organization_members(org)
```

### Workflows

```elixir
# List workflows for org
workflows = Workflows.list_workflows(org)

# Get workflow with all associations
workflow = Workflows.get_workflow_with_graph!(workflow_id)

# List nodes for workflow
nodes = Workflows.list_nodes(workflow)

# List edges for workflow
edges = Workflows.list_edges(workflow)

# Get trigger by webhook token
trigger = Workflows.get_trigger_by_webhook_token("my_token")
```

### Executions

```elixir
# List recent executions
executions = Repo.all(
  from e in WorkflowExecution,
  order_by: [desc: e.inserted_at],
  limit: 10,
  preload: [:node_executions]
)

# Get execution by ID
exec = Executions.get_execution!(execution_id)
exec = Repo.preload(exec, [:node_executions, :workflow])

# Check execution status
IO.puts("Status: #{exec.status}")
IO.puts("Error: #{exec.error || "none"}")
IO.inspect(exec.trigger_data, label: "Trigger Data")
IO.inspect(exec.context, label: "Final Context")

# Inspect node executions
for ne <- exec.node_executions do
  node = Repo.get!(Node, ne.node_id)
  IO.puts("\n#{node.name} (#{node.type})")
  IO.puts("  Status: #{ne.status}")
  IO.puts("  Error: #{ne.error || "none"}")
  IO.inspect(ne.output, label: "  Output", limit: 100)
end
```

### Conversations

```elixir
# List recent conversations
convos = Repo.all(
  from c in Conversation,
  order_by: [desc: c.last_activity_at],
  limit: 10,
  preload: [:messages, :agent]
)

# Get conversation with messages
convo = Conversations.get_conversation!(convo_id)
convo = Repo.preload(convo, :messages)

# View messages
for msg <- convo.messages do
  IO.puts("[#{msg.role}] #{String.slice(msg.content || "", 0, 100)}")
end
```

### Agents

```elixir
# List agents for org
agents = Agents.list_agents(org)

# Get agent with tools
agent = Agents.get_agent_with_config!(agent_id)

# List tools for agent
tools = Agents.list_tools(agent)
```

### Credentials

```elixir
# List credentials
creds = Credentials.list_credentials(org)

# Get decrypted config (CAREFUL - shows secrets)
config = Credentials.get_config(credential)
```

## Debugging Patterns

### Check Why Execution Failed

```elixir
exec_id = "YOUR_EXECUTION_ID"

exec = Executions.get_execution!(exec_id)
|> Repo.preload([:node_executions, workflow: [:nodes]])

IO.puts("Execution Status: #{exec.status}")
IO.puts("Error: #{exec.error}")

# Find failed nodes
failed = Enum.filter(exec.node_executions, & &1.status == "failed")
for ne <- failed do
  node = Enum.find(exec.workflow.nodes, & &1.id == ne.node_id)
  IO.puts("\nFailed Node: #{node.name} (#{node.type})")
  IO.puts("Error: #{ne.error}")
  IO.inspect(ne.input, label: "Input")
end
```

### Trace Execution Flow

```elixir
exec_id = "YOUR_EXECUTION_ID"

exec = Executions.get_execution!(exec_id)
|> Repo.preload([:node_executions, workflow: [:nodes]])

# Sort by execution time
sorted = Enum.sort_by(exec.node_executions, & &1.started_at)

for ne <- sorted do
  node = Enum.find(exec.workflow.nodes, & &1.id == ne.node_id)
  IO.puts("#{ne.started_at} - #{node.name} (#{ne.status})")
end
```

### Check Condition Results

```elixir
# Find condition node executions
condition_execs = Repo.all(
  from ne in NodeExecution,
  join: n in Node, on: n.id == ne.node_id,
  where: n.type == "condition" and ne.execution_id == ^exec_id,
  preload: [node: n]
)

for ce <- condition_execs do
  IO.puts("Condition: #{ce.node.name}")
  IO.inspect(ce.output, label: "Result")
end
```

### View HTTP Request Details

```elixir
http_execs = Repo.all(
  from ne in NodeExecution,
  join: n in Node, on: n.id == ne.node_id,
  where: n.type == "http_request" and ne.execution_id == ^exec_id,
  preload: [node: n]
)

for he <- http_execs do
  IO.puts("HTTP: #{he.node.name}")
  IO.puts("Config: #{inspect(he.node.config)}")
  IO.puts("Status: #{he.status}")
  IO.inspect(he.output, label: "Response")
end
```

## Mix Tasks

```bash
# Run one-off query
mix run -e '
alias Agentic.Repo
alias Agentic.Accounts.User

users = Repo.all(User)
IO.puts("Total users: #{length(users)}")
'

# Check database connectivity
mix ecto

# Show migrations status
mix ecto.migrations

# Rollback last migration
mix ecto.rollback

# Reset database
mix ecto.reset  # drop + create + migrate
```

## Useful Ecto Queries

```elixir
# Count records
Repo.aggregate(WorkflowExecution, :count, :id)

# Filter by status
Repo.all(from e in WorkflowExecution, where: e.status == "failed")

# Date range
yesterday = DateTime.add(DateTime.utc_now(), -1, :day)
Repo.all(from e in WorkflowExecution, where: e.inserted_at > ^yesterday)

# Join and filter
Repo.all(
  from e in WorkflowExecution,
  join: w in Workflow, on: w.id == e.workflow_id,
  where: w.name == "Lead Qualification Bot",
  order_by: [desc: e.inserted_at],
  limit: 5
)

# Group and count
Repo.all(
  from e in WorkflowExecution,
  group_by: e.status,
  select: {e.status, count(e.id)}
)
```

## Key Tips

1. **Always preload associations** - Avoid N+1 queries
2. **Use `Repo.one` for single results** - Returns nil if not found
3. **Use `Repo.one!` when result required** - Raises if not found
4. **Check `changeset.errors`** - When inserts/updates fail
5. **Use `inspect/2` with `:limit`** - For large data structures
6. **Use `Repo.explain/2`** - To analyze query performance
