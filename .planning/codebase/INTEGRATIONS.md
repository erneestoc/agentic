# External Integrations

**Analysis Date:** 2026-01-22

## APIs & External Services

**LLM Providers:**
- Anthropic (Claude) - AI chat and tool calling
  - SDK/Client: `Req` HTTP client
  - Implementation: `lib/agentic/llm/anthropic.ex`
  - Base URL: `https://api.anthropic.com/v1`
  - Auth: API key via `x-api-key` header
  - Features: Messages API, tool use, system prompts, streaming support planned

- OpenAI-compatible APIs - Generic OpenAI protocol support
  - SDK/Client: `Req` HTTP client
  - Implementation: `lib/agentic/llm/openai_compatible.ex`
  - Base URL: Configurable (default `https://api.openai.com/v1`)
  - Auth: Bearer token via `authorization` header
  - Supports: OpenAI, LM Studio, other compatible endpoints

**Messaging & Communication:**
- WhatsApp Cloud API - SMS/messaging integration
  - SDK/Client: `Req` HTTP client
  - Implementation: `lib/agentic/integrations/whatsapp/adapter.ex`
  - Base URL: `https://graph.facebook.com/v18.0`
  - Auth: Bearer token via `authorization` header
  - Features: Text messages, template messages, interactive buttons, media handling, webhooks
  - Config stored in: `integrations.config` map with `phone_number_id`, `access_token`

- Email (IMAP) - Email inbox integration
  - Implementation: `lib/agentic/integrations/email_inbox.ex`
  - Protocol: IMAP for receiving emails
  - Config: `imap_host`, `imap_port`, `imap_username`
  - Password: Encrypted via `cloak_ecto` as `imap_password_encrypted`
  - Features: Polling support, last UID tracking

## Data Storage

**Databases:**
- PostgreSQL 12+ (primary)
  - Connection: Environment variable `DATABASE_URL`
  - Client: `Postgrex` via Ecto
  - Config: `lib/agentic/repo.ex` (Ecto.Repo definition)
  - Development: `config/dev.exs` (localhost:5432, agentic_dev)
  - Production: Runtime via `DATABASE_URL` env var

**File Storage:**
- Local filesystem only (no S3 or cloud storage detected)

**Caching:**
- Not detected - no Redis or memcached integration

## Authentication & Identity

**Auth Provider:**
- Custom implementation - No third-party OAuth/SAML detected
- Password-based authentication with bcrypt hashing
  - Implementation: `lib/agentic/accounts.ex`
  - Hashing: `bcrypt_elixir` 3.3.2

**Credential Management:**
- Encrypted credential storage via `cloak_ecto`
  - Schema: `lib/agentic/credentials.ex`
  - Encrypted fields: Passwords, API keys, tokens
  - Used by: Integrations to store sensitive config

## Monitoring & Observability

**Error Tracking:**
- Not detected - No Sentry, Rollbar, or similar

**Logs:**
- Standard Elixir Logger
  - Config: `config/config.exs` (line 69-71)
  - Format: `$time $metadata[$level] $message`
  - Metadata: `request_id`

**Telemetry:**
- Phoenix telemetry metrics collection
  - Libraries: `telemetry`, `telemetry_metrics`, `telemetry_poller`
  - Dashboard: Phoenix LiveDashboard available at `/dashboard` in dev

## CI/CD & Deployment

**Hosting:**
- Not specified - Any HTTP-capable host compatible with Elixir/Erlang

**CI Pipeline:**
- Not detected - No GitHub Actions, Travis, or other CI config found

**Deployment:**
- Mix releases via `mix release`
- Environment: `PHX_SERVER=true` to enable HTTP server
- Port: Configurable via `PORT` env var (default 4000)
- SSL: Support for TLS termination via Plug.SSL

## Environment Configuration

**Required env vars:**
- `DATABASE_URL` - PostgreSQL connection (production only, format: `ecto://USER:PASS@HOST/DATABASE`)
- `SECRET_KEY_BASE` - Encryption key for cookies/sessions (generate with `mix phx.gen.secret`)
- `PHX_HOST` - Hostname for URL generation (default: `example.com`)
- `PHX_SERVER` - Enable HTTP server in releases (set to `true`)

**Optional env vars:**
- `PORT` - HTTP server port (default: 4000)
- `POOL_SIZE` - Database pool size (default: 10)
- `POOL_COUNT` - Number of database pools (for multi-core systems)
- `ECTO_IPV6` - Enable IPv6 (set to `true` or `1`)
- `DNS_CLUSTER_QUERY` - For distributed deployments

**Secrets location:**
- Environment variables only (no .env files in repo)
- Production secrets should be injected via deployment platform

## Webhooks & Callbacks

**Incoming:**
- WhatsApp webhooks
  - Endpoint: Custom webhook route (token-based verification)
  - Implementation: `lib/agentic/integrations/whatsapp/adapter.ex` (verify_webhook, parse_webhook)
  - Verification: HMAC token challenge from Meta
  - Payload types: Messages, status updates, media

**Outgoing:**
- HTTP webhooks for integrations
  - Implementation: Generic webhook support in integration system
  - Stored in: `integrations.webhook_token`

## Background Jobs

**Job Queue (Oban):**
- Config: `config/config.exs` (lines 77-85)
- Repository: PostgreSQL (oban stores jobs in `oban_jobs` table)

**Queues:**
- `default` (10 workers) - General purpose jobs
- `workflows` (5 workers) - Workflow execution
- `integrations` (5 workers) - Integration polling/syncing
- `llm` (10 workers) - LLM API calls
- `proactive` (3 workers) - Proactive agent actions

**Job Implementation:**
- Primary: `lib/agentic/workers/workflow_executor.ex`
- Oban jobs marked with `use Oban.Worker`

## Credential Encryption

**Library:** `cloak_ecto` 1.3.0

**Storage:**
- Credentials table: `lib/agentic/credentials.ex`
- Field-level encryption for sensitive data
- Integration configs can reference credentials by ID or store inline

**Usage:**
- Email passwords encrypted in `email_inboxes.imap_password_encrypted`
- API keys encrypted in credentials storage
- Integration credentials via `integration.credential_id` foreign key

---

*Integration audit: 2026-01-22*
