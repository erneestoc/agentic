# Test Automation Workflow Seeds
#
# This script creates a complete test workflow for the "Lead Qualification Bot":
# - A test user and organization
# - LM Studio credentials and agent (optional, for AI node)
# - A workflow with webhook trigger, condition, HTTP request, transforms, and AI nodes
#
# Run with: mix run priv/repo/seeds/test_workflow.exs

alias Agentic.Repo
alias Agentic.Accounts
alias Agentic.Accounts.User
alias Agentic.Credentials
alias Agentic.Agents
alias Agentic.Workflows
alias Agentic.Workflows.Workflow

IO.puts("Starting test workflow seeds...")

# =============================================================================
# Step 1: Create Test User and Organization
# =============================================================================

IO.puts("\n[1/6] Creating test user and organization...")

# Check if user already exists
user =
  case Repo.get_by(User, email: "test@example.com") do
    nil ->
      # Create user with hashed password for testing
      {:ok, user} =
        %User{}
        |> User.email_changeset(%{email: "test@example.com"})
        |> Ecto.Changeset.put_change(:hashed_password, Bcrypt.hash_pwd_salt("testpassword123"))
        |> Ecto.Changeset.put_change(:confirmed_at, DateTime.utc_now(:second))
        |> Repo.insert()

      IO.puts("  Created user: test@example.com")
      user

    existing_user ->
      IO.puts("  User already exists: test@example.com")
      existing_user
  end

# Check if organization already exists
org =
  case Accounts.get_organization_by_slug("test-organization") do
    nil ->
      {:ok, org} = Accounts.create_organization(user, %{name: "Test Organization"})
      IO.puts("  Created organization: Test Organization")
      org

    existing_org ->
      IO.puts("  Organization already exists: Test Organization")
      existing_org
  end

# Set as user's current organization
{:ok, _user} = Accounts.set_current_organization(user, org)

# =============================================================================
# Step 2: Create LM Studio Credential (Optional - for AI node)
# =============================================================================

IO.puts("\n[2/6] Creating LM Studio credential...")

credential =
  case Credentials.get_credential_by_name(org, "LM Studio Local") do
    nil ->
      {:ok, cred} =
        Credentials.create_credential(org, %{
          name: "LM Studio Local",
          provider: "lm_studio",
          config: %{
            "base_url" => "http://localhost:1234/v1",
            "api_key" => "lm-studio"
          }
        })

      IO.puts("  Created credential: LM Studio Local")
      cred

    existing_cred ->
      IO.puts("  Credential already exists: LM Studio Local")
      existing_cred
  end

# =============================================================================
# Step 3: Create Lead Summarizer Agent (Optional - for AI node)
# =============================================================================

IO.puts("\n[3/6] Creating Lead Summarizer agent...")

agent =
  case Repo.get_by(Agentic.Agents.Agent, organization_id: org.id, name: "Lead Summarizer") do
    nil ->
      {:ok, agent} =
        Agents.create_agent(org, %{
          name: "Lead Summarizer",
          description: "Summarizes lead information for sales team",
          model_provider: "openai_compatible",
          model_name: "local-model",
          system_prompt:
            "You are a helpful sales assistant. Provide brief, actionable summaries of lead information. Be concise and professional.",
          temperature: 0.7,
          enabled: true,
          credential_id: credential.id
        })

      IO.puts("  Created agent: Lead Summarizer")
      agent

    existing_agent ->
      IO.puts("  Agent already exists: Lead Summarizer")
      existing_agent
  end

# =============================================================================
# Step 4: Create Lead Qualification Workflow
# =============================================================================

IO.puts("\n[4/6] Creating Lead Qualification workflow...")

# Delete existing workflow if present (for clean re-seeding)
case Repo.get_by(Workflow, organization_id: org.id, name: "Lead Qualification Bot") do
  nil ->
    :ok

  existing_workflow ->
    IO.puts("  Deleting existing workflow for clean re-seed...")
    Repo.delete!(existing_workflow)
end

{:ok, workflow} =
  Workflows.create_workflow(org, %{
    name: "Lead Qualification Bot",
    description: "Qualifies leads based on score, enriches high-value leads, and generates AI summaries",
    status: "active",
    settings: %{
      "retry_on_failure" => true,
      "max_retries" => 3
    }
  })

IO.puts("  Created workflow: Lead Qualification Bot (ID: #{workflow.id})")

# =============================================================================
# Step 5: Create Workflow Nodes
# =============================================================================

IO.puts("\n[5/6] Creating workflow nodes...")

# Node 1: Webhook Trigger
{:ok, webhook_node} =
  Workflows.create_node(workflow, %{
    type: "trigger_webhook",
    name: "Receive Lead",
    position_x: 100.0,
    position_y: 100.0,
    config: %{
      "method" => "POST",
      "description" => "Receives lead data via webhook"
    }
  })

IO.puts("  Created node: Receive Lead (trigger_webhook)")

# Node 2: Condition - Check Score
{:ok, condition_node} =
  Workflows.create_node(workflow, %{
    type: "condition",
    name: "Check Score",
    position_x: 100.0,
    position_y: 250.0,
    config: %{
      "field" => "score",
      "operator" => ">=",
      "value" => "50"
    }
  })

IO.puts("  Created node: Check Score (condition)")

# Node 3: HTTP Request - Enrich Lead (True branch)
{:ok, http_enrich_node} =
  Workflows.create_node(workflow, %{
    type: "http_request",
    name: "Enrich Lead",
    position_x: -100.0,
    position_y: 400.0,
    config: %{
      "method" => "GET",
      "url" => "https://jsonplaceholder.typicode.com/users/1",
      "headers" => %{},
      "description" => "Fetches mock enrichment data for qualified leads"
    }
  })

IO.puts("  Created node: Enrich Lead (http_request)")

# Node 4: Transform - Mark Low Priority (False branch)
{:ok, transform_low_node} =
  Workflows.create_node(workflow, %{
    type: "transform_data",
    name: "Mark Low Priority",
    position_x: 300.0,
    position_y: 400.0,
    config: %{
      "mapping" => %{
        "qualified" => "false",
        "priority" => "low",
        "reason" => "Score below threshold",
        "original_name" => "{{name}}",
        "original_email" => "{{email}}",
        "original_score" => "{{score}}"
      }
    }
  })

IO.puts("  Created node: Mark Low Priority (transform_data)")

# Node 5: AI Summary (Both branches merge here)
{:ok, ai_summary_node} =
  Workflows.create_node(workflow, %{
    type: "ai_assistant",
    name: "AI Summary",
    position_x: 100.0,
    position_y: 550.0,
    config: %{
      "assistant_id" => agent.id,
      "context" =>
        "Summarize this lead for the sales team:\n\nName: {{name}}\nEmail: {{email}}\nScore: {{score}}\n\nProvide a brief 1-2 sentence summary and recommend next steps."
    }
  })

IO.puts("  Created node: AI Summary (ai_assistant)")

# Node 6: Final Transform - Format Output
{:ok, final_transform_node} =
  Workflows.create_node(workflow, %{
    type: "transform_data",
    name: "Format Output",
    position_x: 100.0,
    position_y: 700.0,
    config: %{
      "mapping" => %{
        "lead_name" => "{{name}}",
        "lead_email" => "{{email}}",
        "lead_score" => "{{score}}",
        "processed_at" => "{{_timestamp}}",
        "workflow_completed" => "true"
      }
    }
  })

IO.puts("  Created node: Format Output (transform_data)")

# =============================================================================
# Step 6: Create Workflow Edges
# =============================================================================

IO.puts("\n[6/6] Creating workflow edges...")

# Edge 1: Webhook → Condition
{:ok, _edge1} =
  Workflows.create_edge(workflow, %{
    source_node_id: webhook_node.id,
    target_node_id: condition_node.id,
    source_handle: "output",
    target_handle: "input",
    label: "Lead Data"
  })

IO.puts("  Created edge: Receive Lead → Check Score")

# Edge 2: Condition (true) → HTTP Enrich
{:ok, _edge2} =
  Workflows.create_edge(workflow, %{
    source_node_id: condition_node.id,
    target_node_id: http_enrich_node.id,
    source_handle: "true",
    target_handle: "input",
    label: "High Score",
    condition: %{"branch" => "true"}
  })

IO.puts("  Created edge: Check Score (true) → Enrich Lead")

# Edge 3: Condition (false) → Transform Low
{:ok, _edge3} =
  Workflows.create_edge(workflow, %{
    source_node_id: condition_node.id,
    target_node_id: transform_low_node.id,
    source_handle: "false",
    target_handle: "input",
    label: "Low Score",
    condition: %{"branch" => "false"}
  })

IO.puts("  Created edge: Check Score (false) → Mark Low Priority")

# Edge 4: HTTP Enrich → AI Summary
{:ok, _edge4} =
  Workflows.create_edge(workflow, %{
    source_node_id: http_enrich_node.id,
    target_node_id: ai_summary_node.id,
    source_handle: "output",
    target_handle: "input",
    label: "Enriched Data"
  })

IO.puts("  Created edge: Enrich Lead → AI Summary")

# Edge 5: Transform Low → AI Summary
{:ok, _edge5} =
  Workflows.create_edge(workflow, %{
    source_node_id: transform_low_node.id,
    target_node_id: ai_summary_node.id,
    source_handle: "output",
    target_handle: "input",
    label: "Low Priority Data"
  })

IO.puts("  Created edge: Mark Low Priority → AI Summary")

# Edge 6: AI Summary → Final Transform
{:ok, _edge6} =
  Workflows.create_edge(workflow, %{
    source_node_id: ai_summary_node.id,
    target_node_id: final_transform_node.id,
    source_handle: "output",
    target_handle: "input",
    label: "With AI Summary"
  })

IO.puts("  Created edge: AI Summary → Format Output")

# =============================================================================
# Create Webhook Trigger
# =============================================================================

IO.puts("\nCreating webhook trigger...")

# Use a deterministic token for easy testing (in production, let it auto-generate)
{:ok, trigger} =
  Workflows.create_trigger(workflow, %{
    type: "webhook",
    enabled: true,
    webhook_token: "test_lead_qualification_webhook_token",
    config: %{
      "description" => "Receives lead data for qualification"
    }
  })

IO.puts("  Created webhook trigger with token: #{trigger.webhook_token}")

# =============================================================================
# Summary
# =============================================================================

IO.puts("""

================================================================================
Test Workflow Seeding Complete!
================================================================================

User:
  Email: test@example.com
  Password: testpassword123

Organization:
  Name: Test Organization
  Slug: test-organization

Workflow:
  Name: Lead Qualification Bot
  ID: #{workflow.id}
  Status: active

Nodes Created:
  1. Receive Lead (trigger_webhook) - Entry point
  2. Check Score (condition) - score >= 50
  3. Enrich Lead (http_request) - True branch
  4. Mark Low Priority (transform_data) - False branch
  5. AI Summary (ai_assistant) - Merge point
  6. Format Output (transform_data) - Final output

Webhook Trigger:
  Token: #{trigger.webhook_token}
  URL: POST http://localhost:4000/api/webhooks/trigger/#{trigger.webhook_token}

Test Commands:
--------------

High Score (triggers enrichment):
  curl -X POST http://localhost:4000/api/webhooks/trigger/#{trigger.webhook_token} \\
    -H "Content-Type: application/json" \\
    -d '{"name": "John Doe", "email": "john@example.com", "score": 75}'

Low Score (skips enrichment):
  curl -X POST http://localhost:4000/api/webhooks/trigger/#{trigger.webhook_token} \\
    -H "Content-Type: application/json" \\
    -d '{"name": "Jane Doe", "email": "jane@example.com", "score": 30}'

Note: The AI Summary node requires LM Studio running at http://localhost:1234
      If LM Studio is not available, that node will fail but other nodes will execute.

================================================================================
""")
