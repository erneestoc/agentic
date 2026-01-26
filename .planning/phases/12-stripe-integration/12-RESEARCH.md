# Phase 12: Stripe Integration - Research

**Researched:** 2026-01-26
**Domain:** Stripe Payment Links API, webhook handling, Elixir/Phoenix integration
**Confidence:** HIGH

## Summary

This phase integrates Stripe Payment Links and webhook handling into the existing Agentic platform. The codebase is an Elixir/Phoenix application using LiveView, Ecto with PostgreSQL, Oban for background jobs, and Req for HTTP. It already has a credential system with AES-256-GCM encryption, a webhook controller with raw body caching (for signature verification), a well-defined node processor behaviour pattern, and a tool registry for AI agent integrations.

The recommended approach is to use `stripity_stripe ~> 3.2` as the Stripe SDK. While a lighter Req-based approach (Dashbit pattern) is viable since the project already uses Req, the scope of this phase -- Payment Links creation, webhook signature verification, and typed API responses -- is well-served by the mature stripity_stripe library which provides `Stripe.PaymentLink.create/2` and `Stripe.Webhook.construct_event/4` out of the box.

**Primary recommendation:** Use `stripity_stripe ~> 3.2` for Stripe API calls and webhook verification. Follow existing codebase patterns for credentials (add "stripe" to providers list), node processors (implement the Behaviour callback), webhook routing (add dedicated `/api/webhooks/stripe` endpoint), and tool registry (add "stripe" tool type).

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| stripity_stripe | ~> 3.2 | Stripe API client and webhook verification | De facto Elixir Stripe SDK; maintained by beam-community; provides typed structs for PaymentLink, Webhook, Event |
| req | ~> 0.5 | HTTP client (already in project) | Used by stripity_stripe under the hood for HTTP; already a dependency |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| oban | ~> 2.18 | Background job processing (already in project) | Queue workflow executions triggered by Stripe webhooks |
| jason | ~> 1.2 | JSON encoding/decoding (already in project) | Stripe API communication, webhook payload parsing |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| stripity_stripe | Req-based custom wrapper (Dashbit pattern) | Lighter dependency, but must hand-roll PaymentLink API calls and webhook signature verification; stripity_stripe already handles both well |
| stripity_stripe | stripe-elixir (sikanhe/stripe-elixir) | Less maintained, fewer features than stripity_stripe |

**Installation:**
```bash
# Add to mix.exs deps
{:stripity_stripe, "~> 3.2"}
```

**Configuration:**
```elixir
# config/config.exs - DO NOT set global API key
# Keys are per-credential, passed at call time via opts
config :stripity_stripe, json_library: Jason
```

## Architecture Patterns

### Recommended Project Structure
```
lib/
├── agentic/
│   ├── credentials/
│   │   └── credential.ex              # Add "stripe" to @providers
│   ├── integrations/
│   │   └── stripe/
│   │       ├── adapter.ex             # Stripe API wrapper (PaymentLink, key validation)
│   │       └── webhook_handler.ex     # Event processing, idempotency
│   ├── executions/
│   │   └── node_processors/
│   │       ├── create_payment_link.ex # Workflow node processor
│   │       └── trigger_stripe.ex      # Stripe trigger processor
│   ├── workflows/
│   │   ├── node_types.ex              # Add "create_payment_link" node type
│   │   └── trigger.ex                 # Add "stripe" to @trigger_types
│   └── agents/
│       └── tool_registry.ex           # Add "stripe" tool type
├── agentic_web/
│   ├── controllers/
│   │   └── webhook_controller.ex      # Add receive_stripe/2 handler
│   └── plugs/
│       └── verify_webhook_signature.ex # Add :stripe provider
```

### Pattern 1: Per-Request API Key (Critical)
**What:** Pass Stripe API key per request rather than configuring globally, since each organization has its own Stripe credentials.
**When to use:** Every Stripe API call.
**Example:**
```elixir
# Source: stripity_stripe hexdocs - opts parameter
defmodule Agentic.Integrations.Stripe.Adapter do
  alias Agentic.Credentials

  def create_payment_link(credential, params) do
    {:ok, config} = Credentials.get_config(credential)
    api_key = get_active_key(config, params[:mode] || "test")

    Stripe.PaymentLink.create(
      %{
        line_items: params.line_items,
        metadata: params.metadata || %{},
        after_completion: build_after_completion(params)
      },
      api_key: api_key
    )
  end

  defp get_active_key(config, "test"), do: config["test_secret_key"]
  defp get_active_key(config, "live"), do: config["live_secret_key"]
end
```

### Pattern 2: Credential Storage (Following Existing Pattern)
**What:** Store Stripe credentials using the existing encrypted credential system. Add "stripe" to the providers list and store test/live key pairs in the encrypted config JSON.
**When to use:** Credential creation/update.
**Example:**
```elixir
# Credential config structure (encrypted as JSON):
%{
  "test_secret_key" => "sk_test_...",
  "test_webhook_secret" => "whsec_...",
  "live_secret_key" => "sk_live_...",
  "live_webhook_secret" => "whsec_..."
}

# Validation on save - verify keys work:
defp validate_stripe_key(api_key) do
  case Stripe.Balance.retrieve(%{}, api_key: api_key) do
    {:ok, _balance} -> :ok
    {:error, _} -> {:error, :invalid_key}
  end
end
```

### Pattern 3: Webhook Entry Point (Dedicated Endpoint)
**What:** Add a dedicated `/api/webhooks/stripe` endpoint rather than routing through the generic webhook token system, because Stripe sends webhooks to a fixed URL and uses its own signature verification.
**When to use:** Stripe webhook reception.
**Rationale:** Stripe webhooks differ from the existing token-based webhook pattern. Stripe sends events to a configured URL with HMAC-SHA256 signatures. A dedicated endpoint simplifies routing and matches Stripe's Dashboard configuration UX.
**Example:**
```elixir
# In router.ex - add to existing webhook scope
scope "/api/webhooks", AgenticWeb do
  pipe_through :api
  # ... existing routes ...
  post "/stripe/:credential_id", WebhookController, :receive_stripe
end
```

### Pattern 4: Node Processor (Following Existing Pattern)
**What:** Implement `Agentic.Executions.NodeProcessors.Behaviour` for the Stripe Payment Link node.
**When to use:** Workflow execution of "create_payment_link" nodes.
**Example:**
```elixir
defmodule Agentic.Executions.NodeProcessors.CreatePaymentLink do
  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Integrations.Stripe.Adapter

  @impl true
  def execute(node, context) do
    config = node.config
    credential_id = config["credential_id"] || config[:credential_id]
    credential = Agentic.Credentials.get_credential!(credential_id)

    # Resolve template expressions in line items
    line_items = resolve_line_items(config["line_items"], context)
    metadata = resolve_metadata(config["metadata"], context)
    mode = get_stripe_mode(context)

    case Adapter.create_payment_link(credential, %{
      line_items: line_items,
      metadata: metadata,
      mode: mode,
      success_url: config["success_url"],
      cancel_url: config["cancel_url"]
    }) do
      {:ok, %Stripe.PaymentLink{url: url, id: id}} ->
        {:ok, %{url: url, payment_link_id: id, mode: mode}}

      {:error, %Stripe.Error{message: msg}} ->
        {:error, msg}
    end
  end
end
```

### Pattern 5: Webhook Signature Verification (Stripe-specific)
**What:** Always verify Stripe webhook signatures using `Stripe.Webhook.construct_event/4`. The raw body is already available via `conn.assigns[:raw_body]` from the existing `CacheBodyReader`.
**When to use:** Every incoming Stripe webhook.
**Recommendation:** Always verify. This is a payment system -- never skip verification, even in development. Use Stripe CLI for local testing which provides a test webhook secret.
**Example:**
```elixir
# In webhook_controller.ex
def receive_stripe(conn, %{"credential_id" => credential_id}) do
  raw_body = conn.assigns[:raw_body]
  [signature] = get_req_header(conn, "stripe-signature")

  credential = Agentic.Credentials.get_credential!(credential_id)
  {:ok, config} = Agentic.Credentials.get_config(credential)
  webhook_secret = config["test_webhook_secret"] || config["live_webhook_secret"]

  case Stripe.Webhook.construct_event(raw_body, signature, webhook_secret) do
    {:ok, %Stripe.Event{type: "checkout.session.completed"} = event} ->
      handle_checkout_completed(event, credential)
      json(conn, %{received: true})

    {:ok, _event} ->
      # Unhandled event type
      json(conn, %{received: true})

    {:error, reason} ->
      conn |> put_status(400) |> json(%{error: inspect(reason)})
  end
end
```

### Pattern 6: Tool Registration (Following Knowledge Tool Pattern)
**What:** Register a "stripe" tool type in the ToolRegistry for AI agents, following the same pattern as the "knowledge" tool type.
**When to use:** AI agent tool execution for Stripe operations.
**Example:**
```elixir
# In tool_registry.ex - add to execute_single_tool/3 case statement
"stripe" -> execute_stripe_tool(tool_config, arguments, context)

# Implementation
defp execute_stripe_tool(config, arguments, _context) do
  credential_id = config[:credential_id] || config["credential_id"]
  credential = Agentic.Credentials.get_credential!(credential_id)

  case arguments do
    %{"action" => "create_payment_link"} ->
      Agentic.Integrations.Stripe.Adapter.create_payment_link(credential, %{
        line_items: arguments["line_items"],
        metadata: arguments["metadata"],
        mode: arguments["mode"] || "test"
      })
    _ ->
      {:error, "Unknown Stripe action"}
  end
end
```

### Anti-Patterns to Avoid
- **Global API key configuration:** Never set `config :stripity_stripe, api_key: "..."` globally. Each organization has different Stripe credentials; always pass `api_key:` per request.
- **Skipping webhook verification:** This is payment infrastructure -- always verify signatures, even in test mode. Use Stripe CLI for local development.
- **Parsing JSON before verification:** The raw body must be preserved for HMAC signature computation. The existing `CacheBodyReader` already handles this.
- **Processing webhooks synchronously:** Acknowledge the webhook immediately with 200, then process asynchronously via Oban to avoid Stripe's timeout (which triggers retries).

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Webhook signature verification | Custom HMAC-SHA256 computation | `Stripe.Webhook.construct_event/4` | Handles timestamp parsing, tolerance checking, multi-signature support |
| Payment Link creation | Raw HTTP POST to Stripe API | `Stripe.PaymentLink.create/2` | Typed params, error handling, API versioning |
| API key validation | Simple HTTP request to Stripe | `Stripe.Balance.retrieve/2` | Proper error typing, handles edge cases |
| Idempotency key generation | UUID-based custom solution | Stripe event ID (`evt_...`) from webhook payload | Already unique per event, standard practice |
| Raw body caching | Custom body reader plug | Existing `AgenticWeb.Plugs.CacheBodyReader` | Already implemented and proven in production for Slack/Twilio |

**Key insight:** The existing codebase already solves the hardest infrastructure problems (raw body caching, credential encryption, webhook routing, node processor framework). This phase is primarily about wiring Stripe-specific logic into these existing patterns.

## Common Pitfalls

### Pitfall 1: Global vs Per-Request API Keys
**What goes wrong:** Setting the Stripe API key globally in config means all organizations share one Stripe account, or the last-configured key wins.
**Why it happens:** stripity_stripe documentation shows global config as the default setup.
**How to avoid:** Always pass `api_key: key` in the opts parameter of every Stripe API call. Never set `config :stripity_stripe, api_key:`.
**Warning signs:** Stripe calls succeeding without passing an API key; wrong organization being charged.

### Pitfall 2: Webhook Body Parsing Destroying Signatures
**What goes wrong:** `Plug.Parsers` consumes the raw body, making signature verification impossible because the HMAC is computed over the exact bytes.
**Why it happens:** Phoenix's default plug pipeline parses JSON before controllers see the request.
**How to avoid:** The existing `CacheBodyReader` already stores raw body in `conn.assigns[:raw_body]`. This infrastructure is in place.
**Warning signs:** `Stripe.Webhook.construct_event/4` always returning `{:error, ...}`.

### Pitfall 3: Duplicate Webhook Processing
**What goes wrong:** Stripe retries webhooks (for up to 3 days with exponential backoff), causing duplicate workflow executions.
**Why it happens:** Network timeouts, server errors, or slow processing cause Stripe to consider the webhook undelivered.
**How to avoid:** Store processed event IDs (the `evt_` prefixed ID from the Stripe event) in a database table with a unique constraint. Check before processing. Return 200 immediately, process asynchronously.
**Warning signs:** Duplicate workflow executions appearing in the executions list for the same Stripe event.

### Pitfall 4: Test vs Live Key Confusion
**What goes wrong:** Using test keys in production or live keys in development, leading to real charges or failed test scenarios.
**Why it happens:** Keys are stored together in the credential config; the mode selection logic is wrong or missing.
**How to avoid:** Store separate test/live key pairs. Use a per-workflow `settings.stripe_mode` field to control which keys are used. Display a clear TEST/LIVE badge on Stripe nodes. Validate key prefix (sk_test_ vs sk_live_) matches the intended mode.
**Warning signs:** `livemode: true` in webhook events during testing; charges appearing on real customers.

### Pitfall 5: Payment Link price_data vs price ID Confusion
**What goes wrong:** Trying to pass raw amount/name data as a `price` string, or using `price_data` incorrectly.
**Why it happens:** Payment Links support both pre-created Price IDs and inline `price_data`, but the API structure differs.
**How to avoid:** For dynamic pricing (which this phase needs for template expressions), use `price_data` with `product_data` nested inside. For existing Stripe products, use `price` directly.
**Warning signs:** Stripe API errors about invalid price parameters.

### Pitfall 6: Webhook Secret vs API Secret
**What goes wrong:** Using the Stripe API secret key (`sk_...`) for webhook signature verification instead of the webhook signing secret (`whsec_...`).
**Why it happens:** Both are "secrets" but serve different purposes. The webhook signing secret is per-endpoint.
**How to avoid:** Store them as separate fields in the credential config: `test_webhook_secret` and `live_webhook_secret`. The credential form should have clearly labeled fields.
**Warning signs:** All webhook signature verifications failing despite correct API key.

## Code Examples

### Creating a Payment Link with Inline Pricing
```elixir
# Source: hexdocs.pm/stripity_stripe/Stripe.PaymentLink.html
def create_payment_link(credential, params) do
  {:ok, config} = Agentic.Credentials.get_config(credential)
  api_key = get_active_key(config, params[:mode] || "test")

  line_items = Enum.map(params.line_items, fn item ->
    %{
      quantity: item["quantity"] || 1,
      price_data: %{
        currency: item["currency"] || "usd",
        unit_amount: round(item["price"] * 100),  # Convert dollars to cents
        product_data: %{
          name: item["name"]
        }
      }
    }
  end)

  stripe_params = %{line_items: line_items}

  stripe_params =
    if params[:metadata] && map_size(params[:metadata]) > 0 do
      Map.put(stripe_params, :metadata, params[:metadata])
    else
      stripe_params
    end

  stripe_params =
    if params[:success_url] do
      Map.put(stripe_params, :after_completion, %{
        type: "redirect",
        redirect: %{url: params[:success_url]}
      })
    else
      stripe_params
    end

  case Stripe.PaymentLink.create(stripe_params, api_key: api_key) do
    {:ok, %Stripe.PaymentLink{url: url, id: id}} ->
      {:ok, %{url: url, id: id}}

    {:error, %Stripe.Error{} = error} ->
      {:error, error.message}
  end
end
```

### Webhook Handler with Idempotency
```elixir
# Source: Stripe webhook best practices + existing codebase patterns
def receive_stripe(conn, %{"credential_id" => credential_id}) do
  raw_body = conn.assigns[:raw_body]

  case get_req_header(conn, "stripe-signature") do
    [signature] ->
      credential = Agentic.Credentials.get_credential!(credential_id)
      {:ok, config} = Agentic.Credentials.get_config(credential)

      # Determine which webhook secret to use based on event livemode
      webhook_secret = config["test_webhook_secret"] || config["live_webhook_secret"]

      case Stripe.Webhook.construct_event(raw_body, signature, webhook_secret) do
        {:ok, %Stripe.Event{} = event} ->
          process_stripe_event(event, credential)
          json(conn, %{received: true})

        {:error, reason} ->
          Logger.warning("Stripe webhook verification failed: #{inspect(reason)}")
          conn |> put_status(400) |> json(%{error: "Invalid signature"})
      end

    [] ->
      conn |> put_status(400) |> json(%{error: "Missing Stripe-Signature header"})
  end
end

defp process_stripe_event(%Stripe.Event{id: event_id, type: "checkout.session.completed"} = event, credential) do
  # Idempotency check: skip if already processed
  unless already_processed?(event_id) do
    mark_as_processing(event_id)

    session = event.data.object

    # Find triggers listening for Stripe checkout completion
    triggers = Workflows.list_triggers_by_type("stripe")
    |> Enum.filter(fn t -> t.config["credential_id"] == credential.id end)

    trigger_data = %{
      "event_id" => event_id,
      "session_id" => session.id,
      "payment_status" => session.payment_status,
      "amount_total" => session.amount_total,
      "currency" => session.currency,
      "customer_email" => get_in(session, [:customer_details, :email]),
      "metadata" => session.metadata,
      "mode" => session.mode,
      "livemode" => event.livemode
    }

    for trigger <- triggers do
      {:ok, execution} = Executions.create_execution_from_trigger(trigger, trigger_data)
      WorkflowExecutor.new(%{execution_id: execution.id}) |> Oban.insert()
    end

    mark_as_processed(event_id)
  end
end
```

### Stripe Key Validation on Credential Save
```elixir
# Source: Stripe API - Balance retrieve as lightweight validation
def validate_stripe_credentials(config) do
  errors = []

  # Validate test key if provided
  errors =
    if test_key = config["test_secret_key"] do
      case validate_key(test_key, "sk_test_") do
        :ok -> errors
        {:error, msg} -> [{"test_secret_key", msg} | errors]
      end
    else
      [{"test_secret_key", "required"} | errors]
    end

  # Validate live key if provided (optional for initial setup)
  errors =
    if live_key = config["live_secret_key"] do
      case validate_key(live_key, "sk_live_") do
        :ok -> errors
        {:error, msg} -> [{"live_secret_key", msg} | errors]
      end
    else
      errors
    end

  if Enum.empty?(errors), do: :ok, else: {:error, errors}
end

defp validate_key(key, expected_prefix) do
  cond do
    not String.starts_with?(key, expected_prefix) ->
      {:error, "Key must start with #{expected_prefix}"}

    true ->
      case Stripe.Balance.retrieve(%{}, api_key: key) do
        {:ok, _} -> :ok
        {:error, _} -> {:error, "Invalid API key - verification failed"}
      end
  end
end
```

### Node Type Definition
```elixir
# Added to @node_types in node_types.ex
"create_payment_link" => %{
  label: "Create Payment Link",
  description: "Create a Stripe Payment Link for accepting payments. Returns a checkout URL.",
  category: :action,
  inputs: ["trigger"],
  outputs: ["payment_link", "error"],
  config_schema: %{
    credential_id: %{
      type: :select,
      label: "Stripe Credentials",
      description: "Which Stripe account to use",
      dynamic: :stripe_credentials,
      required: true,
      group: :basic
    },
    line_items: %{
      type: :json,
      label: "Line Items",
      description: "Products to sell. Use {{variable}} for dynamic values.",
      default: ~s([{"name": "Product", "price": 10.00, "quantity": 1}]),
      group: :basic
    },
    currency: %{
      type: :select,
      label: "Currency",
      options: ["usd", "eur", "gbp", "mxn"],
      default: "usd",
      group: :basic
    },
    metadata: %{
      type: :keyvalue,
      label: "Metadata",
      description: "Key-value pairs to attach to the payment link",
      default: %{},
      group: :advanced
    },
    success_url: %{
      type: :string,
      label: "Success URL",
      description: "Where to redirect after payment (optional)",
      default: "",
      group: :advanced
    }
  },
  defaults: %{
    name: "Create Payment Link"
  }
}
```

### Trigger Type Definition
```elixir
# Added to trigger.ex @trigger_types
@trigger_types ~w(webhook schedule email whatsapp manual stripe)

# Stripe trigger config schema
"trigger_stripe" => %{
  label: "Stripe Payment",
  description: "Trigger when a Stripe checkout completes.",
  category: :trigger,
  inputs: [],
  outputs: ["payment"],
  config_schema: %{
    credential_id: %{
      type: :select,
      label: "Stripe Credentials",
      dynamic: :stripe_credentials
    }
  },
  defaults: %{
    name: "Stripe Payment Trigger"
  }
}
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Stripe Charges API | Payment Intents API | 2019 | Payment Links use Intents under the hood; no direct Charges API needed |
| Manual checkout pages | Stripe Checkout / Payment Links | 2021 | Payment Links eliminate the need for custom checkout UIs |
| Client-side token creation | Server-side Payment Links | 2021 | All operations are server-side; no publishable key needed |
| stripity_stripe 2.x | stripity_stripe 3.2 | 2024 | Better typing, updated API version support |

**Deprecated/outdated:**
- Stripe Charges API: Replaced by Payment Intents; Payment Links abstract this entirely
- Sources API: Replaced by Payment Methods; not relevant for Payment Links

## Open Questions

1. **Webhook secret per mode**
   - What we know: Stripe generates a unique webhook signing secret per registered endpoint. Test and live mode have different signing secrets.
   - What's unclear: Should we register one webhook endpoint URL that handles both test and live, or separate URLs? A single URL with mode detection from the event's `livemode` field is simpler.
   - Recommendation: Single endpoint URL, determine mode from event `livemode` field, use the appropriate webhook secret for verification. Store both `test_webhook_secret` and `live_webhook_secret` in credentials; try both during verification if mode is unknown.

2. **Idempotency storage**
   - What we know: Need to store processed Stripe event IDs to prevent duplicate processing.
   - What's unclear: Separate table vs column on execution vs Oban's built-in uniqueness.
   - Recommendation: Use a simple `stripe_processed_events` table with `event_id` (unique), `credential_id`, `processed_at`, and a TTL-based cleanup (delete events older than 7 days). Alternatively, Oban's unique job feature could be used with the event ID as the unique key.

3. **Currency handling in price_data**
   - What we know: `unit_amount` is in the smallest currency unit (cents for USD, but yen for JPY).
   - What's unclear: How to handle multi-currency correctly when users enter decimal amounts.
   - Recommendation: Accept price in major currency units (e.g., dollars) and convert to smallest units using Stripe's currency definitions. For zero-decimal currencies (JPY, KRW), skip the multiplication.

## Sources

### Primary (HIGH confidence)
- [Stripe.PaymentLink — stripity_stripe v3.2.0](https://hexdocs.pm/stripity_stripe/Stripe.PaymentLink.html) - PaymentLink API functions and types
- [Stripe.Webhook — stripity_stripe v3.2.0](https://hexdocs.pm/stripity_stripe/Stripe.Webhook.html) - `construct_event/4` for webhook verification
- [stripity_stripe README](https://hexdocs.pm/stripity_stripe/readme.html) - Installation, configuration, per-request API key support
- [Create a Payment Link | Stripe API Reference](https://docs.stripe.com/api/payment-link/create) - Payment Link creation parameters, line_items, price_data
- [Payment Link API Guide](https://docs.stripe.com/payment-links/api) - End-to-end Payment Links usage guide
- [Stripe Webhook Documentation](https://docs.stripe.com/webhooks) - Webhook best practices, retry behavior, signature verification
- [Checkout Session Object](https://docs.stripe.com/api/checkout/sessions/object) - Fields available in checkout.session.completed payload

### Secondary (MEDIUM confidence)
- [Dashbit Blog: SDKs with Req: Stripe](https://dashbit.co/blog/sdks-with-req-stripe) - Alternative lightweight approach, webhook verification patterns
- [Stripe Webhooks in Phoenix](https://connerfritz.com/blog/stripe-webhooks-in-phoenix-with-elixir-pattern-matching/) - Phoenix-specific webhook handling patterns
- [Stripe Webhook Idempotency Best Practices](https://docs.stripe.com/webhooks) - Deduplication and retry handling

### Tertiary (LOW confidence)
- None -- all findings verified against primary or secondary sources.

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - stripity_stripe is the established Elixir Stripe library; verified via hexdocs
- Architecture: HIGH - follows existing codebase patterns exactly (credential system, node processors, webhook controller, tool registry all have clear precedents)
- Pitfalls: HIGH - webhook signature verification, raw body caching, and idempotency are well-documented concerns with established solutions

**Research date:** 2026-01-26
**Valid until:** 2026-02-26 (Stripe API is stable; stripity_stripe releases are infrequent)
