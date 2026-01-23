# Technology Stack

**Analysis Date:** 2026-01-22

## Languages

**Primary:**
- Elixir 1.15 - Core application logic
- Erlang/OTP - Runtime environment via Elixir

**Secondary:**
- TypeScript/JavaScript - Frontend assets
- HTML/CSS (Tailwind) - UI templates
- SQL - Database queries via Ecto

## Runtime

**Environment:**
- Erlang/OTP VM via Elixir runtime
- Bandit 1.5+ - HTTP server adapter for Phoenix

**Package Manager:**
- Mix - Elixir package manager
- Lockfile: `mix.lock` (present)

## Frameworks

**Core:**
- Phoenix 1.8.3 - Web framework
  - Purpose: HTTP server, routing, request handling
  - Adapter: Bandit (replaces Cowboy)

**Frontend:**
- Phoenix LiveView 1.1.0 - Real-time UI components
- Phoenix HTML 4.3.0 - HTML template generation
- Tailwind CSS 4.1.12 - Styling framework
- esbuild 0.25.4 - JavaScript bundling

**Database:**
- Ecto SQL 3.13.4 - Database abstraction and query builder
- Postgrex 0.22.0 - PostgreSQL adapter for Ecto

**Job Processing:**
- Oban 2.20.2 - Background job queue
  - Config: `config/config.exs` (lines 77-85)
  - Queues: default, workflows, integrations, llm, proactive

**Authentication & Security:**
- bcrypt_elixir 3.3.2 - Password hashing
- cloak_ecto 1.3.0 - Field-level encryption for sensitive data
- gen_state_machine 3.0 - State machine implementation for workflows

**HTTP & Networking:**
- Req 0.5.17 - HTTP client for external API calls
  - Used by: `Agentic.LLM.Anthropic` (line 26), `Agentic.LLM.OpenAICompatible` (line 24)
  - Used by: WhatsApp adapter, external API calls

**Email:**
- Swoosh 1.21.0 - Email library
  - Local adapter for dev, configurable production adapters

**Utilities:**
- Jason 1.4.4 - JSON encoding/decoding
- Gettext 1.0.2 - Internationalization
- elixir_uuid 1.2.1 - UUID generation
- dns_cluster 0.2.0 - Distributed mode support

**Telemetry & Monitoring:**
- telemetry 1.3.0 - Metrics collection
- telemetry_metrics 1.1.0 - Metrics formatting
- telemetry_poller 1.3.0 - Metrics polling

**Development:**
- Phoenix LiveReload 1.6.2 - Hot code reloading
- Phoenix LiveDashboard 0.8.7 - Runtime monitoring dashboard

## Key Dependencies

**Critical:**
- `phoenix_ecto` 4.7.0 - Integration between Phoenix and Ecto
- `ecto_sql` 3.13.4 - SQL support in Ecto
- `postgrex` 0.22.0 - PostgreSQL connectivity

**Infrastructure:**
- `oban` 2.20.2 - Distributed job processing and scheduling
- `cloak_ecto` 1.3.0 - Encrypted fields for credentials storage
- `req` 0.5.17 - HTTP client for external service integration

**Build & Compilation:**
- `esbuild` 0.10.0 - JavaScript/TypeScript compilation
- `tailwind` 0.4.1 - CSS framework compilation

## Configuration

**Environment:**
- Multi-environment config: `config/config.exs` (base), `config/dev.exs`, `config/test.exs`, `config/prod.exs`, `config/runtime.exs`
- Runtime config for secrets and deployment variables

**Build:**
- `mix.exs` - Project definition with deps and aliases
- `.formatter.exs` - Code formatting rules (Ecto, Ecto SQL, Phoenix, LiveView)
- Esbuild config: `config/config.exs` (lines 48-55)
- Tailwind config: `config/config.exs` (lines 58-66)

**Key Configurations:**
- Database: PostgreSQL with Ecto
- Endpoint: Bandit adapter on port 4000 (dev), 443 (prod)
- Mailer: Local adapter (dev), Swoosh configurable (prod)
- Oban: 5 job queues with different concurrency limits

## Platform Requirements

**Development:**
- Elixir 1.15+
- Erlang/OTP
- PostgreSQL 12+
- Node.js (for asset compilation, optional)

**Production:**
- PostgreSQL database
- HTTP/HTTPS reverse proxy (optional, Bandit handles HTTP directly)
- Environment variables: `DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_HOST`, `PORT`
- Optional: `MAILGUN_API_KEY` for email, `ECTO_IPV6` for IPv6 support

---

*Stack analysis: 2026-01-22*
