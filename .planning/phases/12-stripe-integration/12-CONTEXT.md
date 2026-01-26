# Phase 12: Stripe Integration - Context

**Gathered:** 2026-01-26
**Status:** Ready for planning

<domain>
## Phase Boundary

Users can accept payments through workflows using Stripe. This includes securely storing Stripe API credentials (test + live), creating Payment Links with configurable line items and metadata, and receiving webhook events when checkout completes. Both a standalone workflow node and an AI assistant tool are provided for Payment Link creation.

</domain>

<decisions>
## Implementation Decisions

### Credential Storage
- Store two key pairs per credential: secret key (sk_) + webhook signing secret (whsec_) for both test and live modes
- No publishable key needed — all operations are server-side
- Test + live pair in a single credential — user provides both sets of keys
- Per-workflow setting controls whether test or live keys are used at runtime
- Validate Stripe keys on save — make an API call to verify they work before persisting

### Payment Link Creation
- Two interfaces: standalone "Create Payment Link" workflow node AND an AI assistant tool (for Phase 13 commerce agents)
- Configurable fields: line items (name, price, quantity), metadata (key-value pairs), currency selection, custom success/cancel URLs
- Line items support template expressions (e.g., {{price}}, {{product_name}}) that resolve from workflow context at runtime
- The tool version uses the same underlying Stripe API integration as the node

### Webhook Handling
- Listen for checkout.session.completed only — no configurable event list
- Pass the full Stripe event object to the workflow — author picks what they need from the payload
- Idempotency and retry handling to prevent duplicate workflow triggers

### Node UX for Authors
- Visual badge on Stripe nodes indicating TEST or LIVE mode based on workflow setting

### Claude's Discretion
- Webhook entry point architecture (dedicated Stripe endpoint vs generic webhook infrastructure)
- Stripe signature verification policy (always verify vs verify-if-configured)
- Credential selection UX (dropdown in node vs workflow-level)
- Payment Link preview/test button in node config
- Execution log detail level for Stripe operations

</decisions>

<specifics>
## Specific Ideas

- Stripe tool for AI assistant follows the same pattern as knowledge search tool — dynamically injected based on configuration
- Template expressions in line items should use the same expression system as other workflow nodes

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope.

</deferred>

---

*Phase: 12-stripe-integration*
*Context gathered: 2026-01-26*
