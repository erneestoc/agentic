# Skill: Webhook Integration

## When to Use
When the user asks to set up webhooks, integrate external services, handle incoming HTTP callbacks, or trigger workflows from external systems.

## Webhook Endpoints

### Workflow Trigger Webhook

**Endpoint:** `POST /api/webhooks/trigger/:token`

Triggers a workflow execution with the request body as trigger data.

**Response:**
```json
{"status": "queued", "execution_id": "uuid"}
```

**Example:**
```bash
curl -X POST http://localhost:4000/api/webhooks/trigger/my_token \
  -H "Content-Type: application/json" \
  -d '{"name": "John", "email": "john@example.com"}'
```

### Integration Webhook (WhatsApp, etc.)

**Endpoint:** `GET/POST /api/webhooks/:token`

- GET: Verification (returns challenge for WhatsApp)
- POST: Receive events (messages, status updates)

## Creating Workflow Triggers

### Via Seeds

```elixir
{:ok, trigger} =
  Workflows.create_trigger(workflow, %{
    type: "webhook",
    enabled: true,
    webhook_token: "my_deterministic_token",  # For testing
    config: %{
      "description" => "Receives data from external service"
    }
  })
```

### Auto-Generated Token

```elixir
# Let the system generate a secure token
{:ok, trigger} =
  Workflows.create_trigger(workflow, %{
    type: "webhook",
    enabled: true,
    config: %{}
  })

IO.puts("Token: #{trigger.webhook_token}")
# => Token: aB3dE5fG7hI9jK1lM3nO5pQ7rS9tU1vW3xY5zA7bC9dE
```

## Webhook Controller

**File:** `lib/agentic_web/controllers/webhook_controller.ex`

### Key Functions

```elixir
# Handle workflow trigger
def trigger(conn, %{"token" => token}) do
  trigger = Workflows.get_trigger_by_webhook_token(token)
  workflow = Workflows.get_workflow!(trigger.workflow_id)
  org = Accounts.get_organization!(workflow.organization_id)

  # Queue execution
  {:ok, execution} = Executions.create_execution(org, %{
    workflow_id: workflow.id,
    trigger_id: trigger.id,
    trigger_data: conn.body_params,
    status: "pending"
  })

  # Queue Oban job
  %{execution_id: execution.id}
  |> Agentic.Workers.WorkflowExecutor.new()
  |> Oban.insert()

  json(conn, %{status: "queued", execution_id: execution.id})
end
```

## WhatsApp Webhook Flow

### Verification (GET)

```elixir
def webhook(conn, %{"hub.mode" => "subscribe", "hub.verify_token" => token, "hub.challenge" => challenge}) do
  integration = Integrations.get_integration_by_webhook_token(token)

  if integration do
    text(conn, challenge)
  else
    send_resp(conn, 403, "Forbidden")
  end
end
```

### Message Reception (POST)

```elixir
def webhook(conn, %{"entry" => entries} = params) do
  # Parse WhatsApp webhook payload
  for entry <- entries do
    for change <- entry["changes"] do
      case change["value"] do
        %{"messages" => messages} ->
          handle_messages(messages, change["value"])

        %{"statuses" => statuses} ->
          handle_statuses(statuses)

        _ -> :ok
      end
    end
  end

  json(conn, %{status: "ok"})
end
```

## Testing Webhooks

### Using curl

```bash
# Trigger workflow
curl -X POST http://localhost:4000/api/webhooks/trigger/TOKEN \
  -H "Content-Type: application/json" \
  -d '{"key": "value"}'

# Simulate WhatsApp message
curl -X POST http://localhost:4000/api/webhooks/WHATSAPP_TOKEN \
  -H "Content-Type: application/json" \
  -d '{
    "entry": [{
      "changes": [{
        "value": {
          "messages": [{
            "from": "1234567890",
            "type": "text",
            "text": {"body": "Hello"}
          }]
        }
      }]
    }]
  }'
```

### Using IEx

```elixir
# Find trigger
trigger = Workflows.get_trigger_by_webhook_token("my_token")

# Manual execution (bypassing webhook)
{:ok, execution} = Executions.create_execution(org, %{
  workflow_id: trigger.workflow_id,
  trigger_id: trigger.id,
  trigger_data: %{"test" => "data"},
  status: "pending"
})

# Queue job
%{execution_id: execution.id}
|> Agentic.Workers.WorkflowExecutor.new()
|> Oban.insert()
```

## Security Considerations

1. **Use HTTPS in production** - Never expose webhooks over HTTP
2. **Validate tokens** - Always verify webhook_token exists
3. **Rate limit** - Implement rate limiting for public endpoints
4. **Validate payloads** - Check expected structure before processing
5. **Log requests** - For debugging and audit trails
6. **Use deterministic tokens only for testing** - Production should auto-generate

## Integration Webhook Setup

### Creating WhatsApp Integration

```elixir
# Create credential
{:ok, cred} = Credentials.create_credential(org, %{
  name: "WhatsApp Business",
  provider: "whatsapp",
  config: %{
    "access_token" => "YOUR_ACCESS_TOKEN",
    "phone_number_id" => "123456789"
  }
})

# Create integration
{:ok, integration} = Integrations.create_integration(org, %{
  type: "whatsapp",
  name: "WhatsApp Business",
  status: "active",
  credential_id: cred.id,
  config: %{
    "verify_token" => "my_verify_token"
  }
})

# The webhook URL is:
# POST https://yourapp.com/api/webhooks/#{integration.webhook_token}
```

## Webhook Token Lookup

```elixir
# For workflow triggers
Workflows.get_trigger_by_webhook_token(token)

# For integrations (WhatsApp, etc.)
Integrations.get_integration_by_webhook_token(token)
```

## Debugging Webhooks

### Check if token exists

```elixir
token = "my_token"

# Check triggers
trigger = Workflows.get_trigger_by_webhook_token(token)
if trigger, do: IO.puts("Found trigger for workflow: #{trigger.workflow_id}")

# Check integrations
integration = Integrations.get_integration_by_webhook_token(token)
if integration, do: IO.puts("Found integration: #{integration.name}")
```

### Check recent executions for a trigger

```elixir
trigger_id = "uuid"

execs = Repo.all(
  from e in WorkflowExecution,
  where: e.trigger_id == ^trigger_id,
  order_by: [desc: e.inserted_at],
  limit: 5
)

for e <- execs do
  IO.puts("#{e.id} - #{e.status} - #{e.inserted_at}")
end
```
