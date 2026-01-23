# Phase 7: Communication Channels - Research

**Researched:** 2026-01-23
**Domain:** External communication channel integrations (webhooks, email, Slack, SMS)
**Confidence:** MEDIUM

## Summary

This phase implements four communication channels for workflow triggers and actions: HTTP webhooks, inbound email, Slack messaging, and SMS via Twilio. The codebase already has partial webhook infrastructure (token-based routing exists but lacks authentication), a WhatsApp integration pattern to follow, and Swoosh for email sending.

The standard approach for Elixir involves using established libraries rather than building API clients from scratch: `ex_twilio` for Twilio SMS, `slack_elixir` for Slack (Socket Mode + Web API), and webhook parsing from SendGrid/Mailgun for inbound email. All external services use webhook callbacks, which Phoenix handles well via dedicated controller endpoints with signature validation.

**Primary recommendation:** Extend the existing `WebhookController` with HMAC signature verification for each provider, add new integration types to the `Integration` schema, and create node processors following the `SendWhatsApp` pattern.

## Standard Stack

The established libraries/tools for this domain:

### Core

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| `ex_twilio` | 0.10.0 | Twilio SMS API client | Most mature Elixir Twilio client, wraps all API resources |
| `slack_elixir` | 1.2.0 | Slack Socket Mode + Web API | Modern library using Socket Mode (not deprecated RTM API) |
| `swoosh` | 1.21.0 (already installed) | Email sending | Already in project, supports SendGrid/Mailgun adapters |
| `req` | ~0.5 (already installed) | HTTP client | Already in project, used for all external API calls |

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| `twilio_signature_plug` | latest | Twilio webhook signature validation | Validating inbound Twilio webhooks |
| `mailgun_webhook_auth` | 1.0.0 | Mailgun webhook signature validation | If using Mailgun for inbound email |
| `ueberauth` + `ueberauth_slack` | ~0.6 + ~0.4 | Slack OAuth flow | If using Ueberauth pattern for OAuth |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| `ex_twilio` | Direct Req calls | ex_twilio provides resource modules; direct Req is lighter but requires manual API work |
| `slack_elixir` | Direct Req + WebSocket | slack_elixir handles Socket Mode reconnection and rate limiting |
| SendGrid inbound parse | Mailgun inbound routing | Both work similarly; SendGrid is Twilio-owned (consistency) |

**Installation:**
```bash
# Add to mix.exs deps
{:ex_twilio, "~> 0.10"},
{:slack_elixir, "~> 1.2"},
{:twilio_signature_plug, "~> 0.1"}
```

## Architecture Patterns

### Recommended Project Structure

```
lib/agentic/
├── integrations/
│   ├── integration.ex         # Add "slack", "sms" types
│   ├── slack/
│   │   ├── adapter.ex         # Slack API wrapper (like WhatsApp.Adapter)
│   │   ├── oauth.ex           # OAuth flow handling
│   │   └── bot.ex             # Slack.Bot behaviour implementation
│   └── sms/
│       └── adapter.ex         # Twilio SMS wrapper
├── executions/
│   └── node_processors/
│       ├── trigger_slack.ex   # Slack trigger processor
│       ├── trigger_sms.ex     # SMS trigger processor
│       ├── send_slack.ex      # Send Slack message action
│       └── send_sms.ex        # Send SMS action
└── workers/
    └── workflow_executor.ex   # Add new processor mappings

lib/agentic_web/
├── controllers/
│   ├── webhook_controller.ex  # Extend with Slack/Twilio/Email handlers
│   └── slack_oauth_controller.ex  # OAuth callback handling
└── router.ex                  # Add OAuth and webhook routes
```

### Pattern 1: Integration Adapter Pattern

**What:** Wrap external APIs in adapter modules with consistent interface
**When to use:** All external service integrations
**Example:**
```elixir
# Source: Existing WhatsApp.Adapter pattern in codebase
defmodule Agentic.Integrations.SMS.Adapter do
  @moduledoc """
  Twilio SMS API adapter for sending and receiving messages.
  """

  def send_message(config, to, body) do
    # to must be E.164 format: +1234567890
    ExTwilio.Message.create(
      to: to,
      from: config["from_number"],
      body: body
    )
  end

  def parse_webhook(params) do
    # Twilio sends: From, To, Body, MessageSid, etc.
    {:ok, %{
      type: :message,
      from: params["From"],
      to: params["To"],
      body: params["Body"],
      message_sid: params["MessageSid"]
    }}
  end
end
```

### Pattern 2: HMAC Webhook Signature Validation

**What:** Verify webhook authenticity using shared secret and HMAC signature
**When to use:** All external webhooks (Twilio, Slack, SendGrid)
**Example:**
```elixir
# Source: https://www.yellowduck.be/posts/validating-webhook-signatures-in-phoenix
defmodule AgenticWeb.Plugs.VerifyWebhookSignature do
  import Plug.Conn

  def init(opts), do: opts

  def call(conn, opts) do
    provider = Keyword.fetch!(opts, :provider)

    case verify_signature(conn, provider) do
      :ok -> conn
      :error ->
        conn
        |> put_status(403)
        |> Phoenix.Controller.json(%{error: "Invalid signature"})
        |> halt()
    end
  end

  defp verify_signature(conn, :twilio) do
    # Twilio uses X-Twilio-Signature header with HMAC-SHA1
    signature = get_req_header(conn, "x-twilio-signature") |> List.first()
    auth_token = get_twilio_auth_token()

    # Use twilio_signature_plug or manual validation
    expected = compute_twilio_signature(conn, auth_token)
    if Plug.Crypto.secure_compare(signature, expected), do: :ok, else: :error
  end

  defp verify_signature(conn, :slack) do
    # Slack uses X-Slack-Signature with HMAC-SHA256
    signature = get_req_header(conn, "x-slack-signature") |> List.first()
    timestamp = get_req_header(conn, "x-slack-request-timestamp") |> List.first()
    signing_secret = get_slack_signing_secret()

    base_string = "v0:#{timestamp}:#{conn.assigns.raw_body}"
    expected = "v0=" <> (:crypto.mac(:hmac, :sha256, signing_secret, base_string) |> Base.encode16(case: :lower))

    if Plug.Crypto.secure_compare(signature, expected), do: :ok, else: :error
  end
end
```

### Pattern 3: OAuth App Installation Flow

**What:** Three-step OAuth flow for Slack app installation
**When to use:** Slack integration setup
**Example:**
```elixir
# Source: https://docs.slack.dev/authentication/installing-with-oauth/
defmodule AgenticWeb.SlackOAuthController do
  use AgenticWeb, :controller

  @authorize_url "https://slack.com/oauth/v2/authorize"
  @token_url "https://slack.com/api/oauth.v2.access"

  # Step 1: Redirect to Slack authorization
  def authorize(conn, %{"integration_id" => integration_id}) do
    state = sign_state(integration_id)  # Prevent CSRF
    scopes = "chat:write,chat:write.public,channels:history,channels:read"

    url = "#{@authorize_url}?client_id=#{client_id()}&scope=#{scopes}&state=#{state}&redirect_uri=#{redirect_uri()}"
    redirect(conn, external: url)
  end

  # Step 2 & 3: Handle callback, exchange code for token
  def callback(conn, %{"code" => code, "state" => state}) do
    with {:ok, integration_id} <- verify_state(state),
         {:ok, tokens} <- exchange_code(code) do
      # Store bot_token in integration credential
      save_slack_tokens(integration_id, tokens)
      redirect(conn, to: ~p"/integrations/#{integration_id}")
    end
  end

  defp exchange_code(code) do
    body = %{
      client_id: client_id(),
      client_secret: client_secret(),
      code: code,
      redirect_uri: redirect_uri()
    }

    case Req.post(@token_url, form: body) do
      {:ok, %{status: 200, body: %{"ok" => true} = response}} ->
        {:ok, %{
          bot_token: response["access_token"],
          bot_user_id: response["bot_user_id"],
          team_id: response["team"]["id"]
        }}
      _ -> {:error, :oauth_failed}
    end
  end
end
```

### Pattern 4: Node Processor for Send Actions

**What:** Execute workflow action nodes that send messages
**When to use:** send_slack, send_sms node types
**Example:**
```elixir
# Source: Existing SendWhatsApp pattern in codebase
defmodule Agentic.Executions.NodeProcessors.SendSlack do
  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Integrations
  alias Agentic.Integrations.Slack.Adapter

  @impl true
  def execute(node, context) do
    config = node.config

    integration_id = config["integration_id"]
    channel = render_template(config["channel"], context)
    message = render_template(config["message"], context)
    blocks = config["blocks"]  # Optional Block Kit JSON

    integration = Integrations.get_integration!(integration_id)
    slack_config = Integrations.get_slack_config(integration)

    result = if blocks do
      Adapter.post_message(slack_config, channel, message, blocks: blocks)
    else
      Adapter.post_message(slack_config, channel, message)
    end

    case result do
      {:ok, response} -> {:ok, %{success: true, ts: response["ts"], channel: response["channel"]}}
      {:error, reason} -> {:error, reason}
    end
  end

  # Template rendering (same pattern as SendWhatsApp)
  defp render_template(template, context) when is_binary(template) do
    Regex.replace(~r/\{\{(\w+(?:\.\w+)*)\}\}/, template, fn _, path ->
      value = get_in_path(context, path)
      to_string(value || "")
    end)
  end
  defp render_template(other, _context), do: other
end
```

### Anti-Patterns to Avoid

- **Synchronous webhook processing:** Never process webhooks inline - return 200 OK immediately, queue work via Oban
- **Hardcoded credentials:** All API keys and tokens must go through credential system with encryption
- **Missing signature validation:** Every external webhook must verify signatures before processing
- **Blocking OAuth callback:** OAuth token exchange should be fast; store tokens and redirect quickly
- **Raw phone numbers:** Always validate E.164 format for SMS before sending to Twilio

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Twilio API client | HTTP wrapper | `ex_twilio` | Handles pagination, rate limits, auth |
| Slack Socket Mode | WebSocket client | `slack_elixir` | Handles reconnection, heartbeat, rate limiting per channel |
| HMAC signature validation | Manual crypto | `twilio_signature_plug`, Plug.Crypto | Edge cases in URL encoding, timing attacks |
| OAuth state management | Session storage | Signed tokens with expiry | CSRF protection, stateless |
| E.164 phone validation | Regex | ExPhoneNumber or simple format check | International formats are complex |

**Key insight:** External API integrations have subtle edge cases (rate limits, retry logic, signature algorithms) that established libraries handle correctly. Building from scratch invites bugs that only appear in production.

## Common Pitfalls

### Pitfall 1: Webhook Timeout

**What goes wrong:** External service times out waiting for response, retries flood system
**Why it happens:** Processing webhook payload synchronously instead of async
**How to avoid:** Return 200 OK immediately, queue actual work via Oban
**Warning signs:** Duplicate workflow executions, webhook retry logs from provider

### Pitfall 2: Missing Raw Body for Signature Validation

**What goes wrong:** Signature validation fails because body was already parsed/transformed
**Why it happens:** Phoenix parses JSON body before plug can compute signature
**How to avoid:** Configure custom body reader to preserve raw body in conn.assigns
**Warning signs:** All webhook signature validations fail despite correct secrets

```elixir
# In endpoint.ex - preserve raw body for signature validation
plug Plug.Parsers,
  parsers: [:urlencoded, :multipart, :json],
  body_reader: {AgenticWeb.CacheBodyReader, :read_body, []},
  json_decoder: Phoenix.json_library()

# Custom body reader
defmodule AgenticWeb.CacheBodyReader do
  def read_body(conn, opts) do
    {:ok, body, conn} = Plug.Conn.read_body(conn, opts)
    conn = Plug.Conn.assign(conn, :raw_body, body)
    {:ok, body, conn}
  end
end
```

### Pitfall 3: Slack OAuth Token Storage

**What goes wrong:** Token stored insecurely or not associated with correct workspace
**Why it happens:** OAuth returns multiple tokens (bot, user), workspace has team_id
**How to avoid:** Store in credential system with full context (team_id, bot_user_id)
**Warning signs:** Bot posts to wrong workspace, token refresh fails

### Pitfall 4: SMS E.164 Format Rejection

**What goes wrong:** Twilio rejects messages with "invalid To number" error
**Why it happens:** Phone number not in E.164 format (+1234567890)
**How to avoid:** Validate format before sending, require E.164 input (no auto-formatting per CONTEXT.md)
**Warning signs:** 400 errors from Twilio API

### Pitfall 5: SendGrid Attachment Handling

**What goes wrong:** Email attachments are missing or corrupted
**Why it happens:** Default SendGrid format doesn't URL-encode attachments
**How to avoid:** Either enable "POST raw MIME" or handle non-URL-encoded data
**Warning signs:** Attachment count is correct but data is garbled

## Code Examples

Verified patterns from official sources and codebase:

### Webhook Controller Extension

```elixir
# Source: Existing webhook_controller.ex pattern + signature verification docs
defmodule AgenticWeb.WebhookController do
  # ... existing code ...

  # SMS/Twilio webhook handler
  def receive_sms(conn, %{"token" => token} = params) do
    with {:ok, conn} <- verify_twilio_signature(conn),
         integration when not is_nil(integration) <- Integrations.get_integration_by_webhook_token(token),
         {:ok, message} <- Agentic.Integrations.SMS.Adapter.parse_webhook(params) do

      # Queue workflow trigger
      trigger_workflows_for_integration(integration, "sms", message)

      # Return TwiML (empty response = no reply)
      conn
      |> put_resp_content_type("application/xml")
      |> send_resp(200, "<?xml version=\"1.0\" encoding=\"UTF-8\"?><Response></Response>")
    else
      _ ->
        conn |> put_status(400) |> json(%{error: "Invalid request"})
    end
  end

  # Slack Events API handler
  def receive_slack(conn, %{"type" => "url_verification", "challenge" => challenge}) do
    # Slack URL verification challenge
    json(conn, %{challenge: challenge})
  end

  def receive_slack(conn, %{"type" => "event_callback"} = params) do
    with {:ok, conn} <- verify_slack_signature(conn) do
      event = params["event"]
      team_id = params["team_id"]

      # Find integration by team_id
      integration = Integrations.get_slack_integration_by_team(team_id)

      if integration && event["type"] == "message" do
        trigger_workflows_for_integration(integration, "slack", event)
      end

      json(conn, %{ok: true})
    end
  end

  # Inbound email (SendGrid) handler
  def receive_email(conn, params) do
    # SendGrid inbound parse sends multipart form data
    email_data = %{
      from: params["from"],
      to: params["to"],
      subject: params["subject"],
      text: params["text"],
      html: params["html"],
      attachments: parse_attachments(params)
    }

    # Route by recipient address
    case extract_workflow_id_from_email(email_data.to) do
      {:ok, workflow_id, trigger} ->
        trigger_data = Map.put(email_data, :trigger_type, "email")
        queue_workflow_execution(trigger, trigger_data)
        text(conn, "OK")

      :error ->
        text(conn, "Unknown recipient")
    end
  end
end
```

### Slack Bot Module

```elixir
# Source: https://hexdocs.pm/slack_elixir/readme.html
defmodule Agentic.Integrations.Slack.Bot do
  @moduledoc """
  Slack Bot implementation for receiving events via Socket Mode.
  """

  use Slack.Bot

  @impl Slack.Bot
  def handle_event("message", event, _slack) do
    # Handle incoming message event
    unless event["bot_id"] do  # Ignore bot's own messages
      # Find integration by team
      team_id = event["team"]

      case Agentic.Integrations.get_slack_integration_by_team(team_id) do
        nil -> :ok
        integration ->
          message_data = %{
            channel: event["channel"],
            user: event["user"],
            text: event["text"],
            ts: event["ts"],
            thread_ts: event["thread_ts"]
          }

          trigger_workflows_for_integration(integration, "slack", message_data)
      end
    end

    :ok
  end

  @impl Slack.Bot
  def handle_event(_type, _event, _slack), do: :ok
end
```

### Twilio SMS Send

```elixir
# Source: https://hexdocs.pm/ex_twilio/ExTwilio.Message.html
defmodule Agentic.Integrations.SMS.Adapter do
  require Logger

  def send_message(config, to, body) do
    # Configure ex_twilio with integration credentials
    Application.put_env(:ex_twilio, :account_sid, config["account_sid"])
    Application.put_env(:ex_twilio, :auth_token, config["auth_token"])

    case ExTwilio.Message.create(
      to: to,           # Must be E.164: +1234567890
      from: config["from_number"],
      body: body
    ) do
      {:ok, message} ->
        Logger.info("SMS sent: #{message.sid}")
        {:ok, %{sid: message.sid, status: message.status}}

      {:error, %{message: msg}} ->
        Logger.error("SMS failed: #{msg}")
        {:error, msg}
    end
  end
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Slack RTM API | Socket Mode | 2020 | RTM deprecated for new apps; Socket Mode required |
| SMS status callbacks | Fire and forget | Per CONTEXT.md decision | Simpler implementation |
| IMAP polling for email | Inbound parse webhooks | Per CONTEXT.md decision | Real-time, no polling infrastructure |

**Deprecated/outdated:**
- Slack RTM API: Deprecated, use Socket Mode or Events API
- Twilio legacy API endpoints: Use current v2 API paths

## Open Questions

Things that couldn't be fully resolved:

1. **Slack Socket Mode vs Events API HTTP**
   - What we know: slack_elixir uses Socket Mode; Events API uses HTTP webhooks
   - What's unclear: Should we use Socket Mode (requires running process) or HTTP Events API (stateless)?
   - Recommendation: HTTP Events API for consistency with other webhook-based integrations; Socket Mode if real-time latency critical

2. **SendGrid vs Mailgun for Inbound Email**
   - What we know: Both support inbound parse webhooks with similar features
   - What's unclear: Which has better attachment handling, documentation
   - Recommendation: SendGrid (Twilio-owned, consistency with SMS); either works

3. **Multi-workspace Slack Support**
   - What we know: OAuth flow supports per-workspace installation
   - What's unclear: Should one integration support multiple workspaces?
   - Recommendation: One integration = one workspace; create multiple integrations for multiple workspaces

## Sources

### Primary (HIGH confidence)
- [ex_twilio Hex docs](https://hexdocs.pm/ex_twilio/) - SMS sending API
- [slack_elixir Hex docs](https://hexdocs.pm/slack_elixir/) - Slack integration patterns
- [Twilio Messaging Webhooks](https://www.twilio.com/docs/messaging/guides/webhook-request) - Inbound SMS parameters
- [Slack OAuth docs](https://docs.slack.dev/authentication/installing-with-oauth/) - OAuth flow
- [Slack chat.postMessage](https://docs.slack.dev/reference/methods/chat.postMessage) - Message API

### Secondary (MEDIUM confidence)
- [SendGrid Inbound Parse](https://www.twilio.com/docs/sendgrid/for-developers/parsing-email/setting-up-the-inbound-parse-webhook) - Email webhook format
- [Phoenix webhook signature validation](https://www.yellowduck.be/posts/validating-webhook-signatures-in-phoenix) - HMAC pattern
- [twilio_signature_plug GitHub](https://github.com/dershodan/twilio_signature_plug) - Twilio signature validation

### Tertiary (LOW confidence)
- WebSearch results for Elixir OAuth patterns - needs validation against official Phoenix docs

## Metadata

**Confidence breakdown:**
- Standard stack: MEDIUM - Libraries verified on Hex.pm with recent releases (ex_twilio 0.10.0 April 2024, slack_elixir 1.2.0 March 2024)
- Architecture: HIGH - Follows existing WhatsApp pattern in codebase
- Pitfalls: MEDIUM - Based on documentation and common patterns, not production experience

**Research date:** 2026-01-23
**Valid until:** 2026-02-23 (30 days - stable domain)
