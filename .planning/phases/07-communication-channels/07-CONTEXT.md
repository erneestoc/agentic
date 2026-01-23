# Phase 7: Communication Channels - Context

**Gathered:** 2026-01-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Enable workflows to be triggered by and send messages through external communication channels. Covers four integrations: HTTP webhooks (fix placeholder), inbound email triggers, Slack messaging (bi-directional), and SMS via Twilio. Each channel provides both trigger capability (start workflows) and/or send capability (workflow actions).

</domain>

<decisions>
## Implementation Decisions

### Webhook behavior
- Authentication: Claude's discretion (likely shared secret header or HMAC signature)
- Response: Immediate 200 OK, workflow runs async in background
- Payload format: JSON only (reject non-JSON requests)
- URL structure: Claude's discretion (per-workflow unique URL recommended)

### Email trigger handling
- Intake method: Webhook from email service (SendGrid/Mailgun inbound parse)
- Routing: By recipient address (each workflow gets unique address like workflow-123@inbound.yourdomain.com)
- Content parsing: Full parsing — subject, body (plain + HTML), from, to, cc, headers, attachments
- Attachments: Claude's discretion on handling (base64 in context vs. storage URL)

### Slack integration
- Scope: Full bi-directional — send messages, receive as triggers, reactions, threads, interactive buttons
- Setup: OAuth app install flow ("Add to Slack" button)
- Triggers: Claude's discretion (likely events + slash commands + @mentions)
- Message format: Both plain text and Block Kit JSON supported

### SMS provider and behavior
- Provider: Twilio only
- Direction: Bi-directional — send SMS AND trigger workflows from inbound replies
- Delivery tracking: Fire and forget (no status webhooks)
- Phone format: E.164 required (+1234567890), no auto-formatting

### Claude's Discretion
- Webhook authentication mechanism (shared secret vs HMAC)
- Webhook URL structure
- Email attachment handling approach
- Slack trigger types (events, commands, mentions)
- Implementation order within phase

</decisions>

<specifics>
## Specific Ideas

- Webhooks should return immediately (200 OK) to avoid timeout issues with callers
- Email uses inbound parse webhooks from email service, not IMAP polling
- Slack needs full OAuth flow for good user experience
- SMS should be simple — E.164 format, no delivery tracking complexity

</specifics>

<deferred>
## Deferred Ideas

- WhatsApp integration — explicitly in v2 requirements (INTG-06), not v1 scope
- Telegram integration — also v2 (INTG-06)
- SMS delivery status tracking — can add later if needed
- Email via IMAP polling — only webhook-based for v1

</deferred>

---

*Phase: 07-communication-channels*
*Context gathered: 2026-01-23*
