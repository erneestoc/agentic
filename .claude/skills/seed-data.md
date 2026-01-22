# Skill: Create Seed Data

## When to Use
When the user asks to create test data, sample workflows, demo data, or needs to set up a development environment with realistic data.

## Instructions

### 1. Create Seed File

**Location:** `priv/repo/seeds/<descriptive_name>.exs`

### 2. Seed File Template

```elixir
# priv/repo/seeds/my_feature_seed.exs
#
# Purpose: Creates test data for [describe feature]
#
# Run with: mix run priv/repo/seeds/my_feature_seed.exs

alias Agentic.Repo
alias Agentic.Accounts
alias Agentic.Accounts.User
alias Agentic.Workflows
alias Agentic.Agents
alias Agentic.Credentials

IO.puts("Starting seed: My Feature...")

# =============================================================================
# Step 1: Get or Create Test User and Organization
# =============================================================================

IO.puts("\n[1/N] Setting up user and organization...")

user =
  case Repo.get_by(User, email: "test@example.com") do
    nil ->
      {:ok, user} =
        %User{}
        |> User.email_changeset(%{email: "test@example.com"})
        |> Ecto.Changeset.put_change(:hashed_password, Bcrypt.hash_pwd_salt("testpassword123"))
        |> Ecto.Changeset.put_change(:confirmed_at, DateTime.utc_now(:second))
        |> Repo.insert()

      IO.puts("  Created user: test@example.com")
      user

    existing ->
      IO.puts("  User exists: test@example.com")
      existing
  end

org =
  case Accounts.get_organization_by_slug("test-organization") do
    nil ->
      {:ok, org} = Accounts.create_organization(user, %{name: "Test Organization"})
      IO.puts("  Created organization: Test Organization")
      org

    existing ->
      IO.puts("  Organization exists: Test Organization")
      existing
  end

# =============================================================================
# Step 2: Create Credentials (if needed)
# =============================================================================

IO.puts("\n[2/N] Creating credentials...")

credential =
  case Credentials.get_credential_by_name(org, "My API Credential") do
    nil ->
      {:ok, cred} =
        Credentials.create_credential(org, %{
          name: "My API Credential",
          provider: "openai",  # openai, anthropic, lm_studio, whatsapp, smtp, imap, generic
          config: %{
            "api_key" => "sk-placeholder",
            "base_url" => "https://api.openai.com/v1"
          }
        })
      IO.puts("  Created credential: My API Credential")
      cred

    existing ->
      IO.puts("  Credential exists: My API Credential")
      existing
  end

# =============================================================================
# Step 3: Create Workflow (Clean Re-seed Pattern)
# =============================================================================

IO.puts("\n[3/N] Creating workflow...")

# Delete existing for clean re-seed
case Repo.get_by(Agentic.Workflows.Workflow, organization_id: org.id, name: "My Test Workflow") do
  nil -> :ok
  existing ->
    IO.puts("  Deleting existing workflow for clean re-seed...")
    Repo.delete!(existing)
end

{:ok, workflow} =
  Workflows.create_workflow(org, %{
    name: "My Test Workflow",
    description: "Description of what this workflow does",
    status: "active",
    settings: %{}
  })

IO.puts("  Created workflow: #{workflow.name} (#{workflow.id})")

# =============================================================================
# Step 4: Create Workflow Nodes
# =============================================================================

IO.puts("\n[4/N] Creating nodes...")

# Trigger Node
{:ok, trigger_node} =
  Workflows.create_node(workflow, %{
    type: "trigger_webhook",
    name: "Webhook Trigger",
    position_x: 100.0,
    position_y: 100.0,
    config: %{"method" => "POST"}
  })
IO.puts("  Created: #{trigger_node.name}")

# Processing Node
{:ok, process_node} =
  Workflows.create_node(workflow, %{
    type: "transform_data",
    name: "Process Data",
    position_x: 100.0,
    position_y: 250.0,
    config: %{
      "mapping" => %{
        "output_field" => "{{input_field}}"
      }
    }
  })
IO.puts("  Created: #{process_node.name}")

# =============================================================================
# Step 5: Create Edges
# =============================================================================

IO.puts("\n[5/N] Creating edges...")

{:ok, _edge} =
  Workflows.create_edge(workflow, %{
    source_node_id: trigger_node.id,
    target_node_id: process_node.id,
    source_handle: "output",
    target_handle: "input",
    label: "Data Flow"
  })
IO.puts("  Created edge: #{trigger_node.name} → #{process_node.name}")

# =============================================================================
# Step 6: Create Webhook Trigger (Deterministic Token)
# =============================================================================

IO.puts("\n[6/N] Creating webhook trigger...")

{:ok, trigger} =
  Workflows.create_trigger(workflow, %{
    type: "webhook",
    enabled: true,
    webhook_token: "my_test_workflow_token",  # Deterministic for testing
    config: %{}
  })

IO.puts("  Created trigger with token: #{trigger.webhook_token}")

# =============================================================================
# Summary
# =============================================================================

IO.puts("""

================================================================================
Seed Complete!
================================================================================

Test User:
  Email: test@example.com
  Password: testpassword123

Workflow: #{workflow.name}
  ID: #{workflow.id}

Test Command:
  curl -X POST http://localhost:4000/api/webhooks/trigger/#{trigger.webhook_token} \\
    -H "Content-Type: application/json" \\
    -d '{"input_field": "test_value"}'

================================================================================
""")
```

### 3. Include in Main Seeds

**File:** `priv/repo/seeds.exs`

```elixir
# Load seed files
Code.require_file("seeds/my_feature_seed.exs", __DIR__)
```

### 4. Run Seeds

```bash
# Run all seeds
mix run priv/repo/seeds.exs

# Run specific seed
mix run priv/repo/seeds/my_feature_seed.exs

# Reset and re-seed
mix ecto.reset && mix run priv/repo/seeds.exs
```

## Common Patterns

### Creating Agents with Tools

```elixir
{:ok, agent} =
  Agents.create_agent(org, %{
    name: "My Agent",
    description: "Agent description",
    model_provider: "openai_compatible",
    model_name: "gpt-4",
    system_prompt: "You are a helpful assistant.",
    temperature: 0.7,
    enabled: true,
    credential_id: credential.id
  })

# Add tool to agent
{:ok, tool} =
  Agents.create_tool(agent, %{
    name: "get_weather",
    description: "Get weather for a location",
    type: "function",
    enabled: true,
    schema: %{
      "type" => "object",
      "properties" => %{
        "location" => %{"type" => "string", "description" => "City name"}
      },
      "required" => ["location"]
    }
  })
```

### Condition Node with Branches

```elixir
# Condition node
{:ok, condition_node} =
  Workflows.create_node(workflow, %{
    type: "condition",
    name: "Check Value",
    position_x: 100.0,
    position_y: 200.0,
    config: %{
      "field" => "score",
      "operator" => ">=",
      "value" => "50"
    }
  })

# True branch edge
{:ok, _} =
  Workflows.create_edge(workflow, %{
    source_node_id: condition_node.id,
    target_node_id: true_path_node.id,
    source_handle: "true",
    target_handle: "input",
    condition: %{"branch" => "true"}
  })

# False branch edge
{:ok, _} =
  Workflows.create_edge(workflow, %{
    source_node_id: condition_node.id,
    target_node_id: false_path_node.id,
    source_handle: "false",
    target_handle: "input",
    condition: %{"branch" => "false"}
  })
```

### Integration with WhatsApp

```elixir
alias Agentic.Integrations

{:ok, integration} =
  Integrations.create_integration(org, %{
    type: "whatsapp",
    name: "WhatsApp Business",
    status: "active",
    config: %{
      "phone_number_id" => "123456789",
      "business_account_id" => "987654321"
    },
    credential_id: whatsapp_credential.id
  })
```

## Key Conventions

1. **Use deterministic webhook tokens** - Makes testing reproducible
2. **Clean re-seed pattern** - Delete existing before recreating
3. **Check for existing data** - Don't duplicate users/orgs
4. **Print progress** - Use `IO.puts` for visibility
5. **Include test commands** - Show how to test the seeded data
6. **Position nodes visually** - Use x/y coords that make sense
7. **Use meaningful names** - Descriptive node and workflow names
