# Conversational Commerce Research

**Domain:** Conversational commerce for workflow automation platform
**Researched:** 2026-01-25
**Overall Confidence:** MEDIUM-HIGH

## Executive Summary

Conversational commerce is experiencing rapid growth, with WhatsApp alone projected to drive $45B in global sales in 2026. The pattern is clear: customers prefer completing purchases without leaving familiar messaging apps. The technology stack has matured, with Stripe Payment Links providing the simplest path to payment completion, WhatsApp Flows enabling in-app forms, and catalog APIs allowing product browsing within chat.

For Agentic v2.0, the opportunity is to leverage existing WhatsApp integration and AI agent capabilities to enable commerce flows. The key insight: **simple patterns cover 80% of use cases**. Payment Links beat embedded checkout. Lead qualification with handoff beats complex in-chat transactions. Message templates with interactive buttons beat free-form catalog browsing.

**Key finding:** The most successful implementations are simple: qualify lead via conversation, generate Payment Link, send link. Complex in-chat checkout rarely justifies the implementation effort.

---

## Commerce Flow Patterns

### Pattern 1: Lead Qualification to Payment

The highest-converting pattern for most B2B and considered purchases (insurance, services, high-value products).

```
[Customer Message] "I need car insurance"
        |
        v
[AI Qualification]
  - Ask: Vehicle type, year, location
  - Ask: Coverage preferences
  - Ask: Budget range
  - BANT: Budget, Authority, Need, Timeline
        |
        v
[Lead Scoring]
  - High score: Generate quote, send payment link
  - Medium score: Schedule call with human
  - Low score: Send resources, nurture sequence
        |
        v
[Quote Generation]
  - Pull pricing from backend/API
  - Generate Stripe Payment Link with metadata
  - Send via WhatsApp with summary
        |
        v
[Payment Completion]
  - Customer clicks link, completes on Stripe
  - Webhook confirms payment
  - Trigger fulfillment workflow
```

**Why this works:**
- 98% open rates on WhatsApp vs 20% email
- AI handles qualification 24/7
- Human escalation for complex cases
- Payment happens on trusted Stripe-hosted page
- No in-app payment complexity

**Implementation for Agentic:**
- AI Agent node handles qualification conversation
- HTTP Request node fetches pricing/generates quote
- Stripe Payment Link creation via HTTP
- Webhook trigger for payment confirmation

### Pattern 2: Catalog Browsing to Cart to Checkout

For e-commerce with existing product catalogs (Shopify, custom).

```
[Customer Message] "Show me running shoes"
        |
        v
[Catalog Query]
  - Search products by keyword/category
  - Filter by availability, price range
        |
        v
[Product Display]
  - WhatsApp: Multi-product message (up to 30 items)
  - Interactive: Product cards with images
  - Buttons: "View Details", "Add to Cart"
        |
        v
[Product Selection]
  - Customer taps product
  - Show: Description, price, variants
  - Buttons: Size/color selection
        |
        v
[Cart Management]
  - Add to session cart (conversation context)
  - "View Cart" shows items + total
  - "Checkout" generates payment link
        |
        v
[Checkout]
  - Generate Stripe Payment Link with line items
  - Include shipping address collection
  - Send link in chat
```

**WhatsApp-specific capabilities:**
- Multi-product messages: Up to 30 products per message
- Single-product messages: Rich product detail cards
- Catalog API: Sync products from Shopify/backend
- Interactive buttons: Up to 3 quick replies or 2 CTAs
- List messages: Up to 10 options in expandable menu

**Implementation for Agentic:**
- AI Agent maintains cart in conversation memory
- HTTP Request to Shopify/catalog API
- WhatsApp node sends product messages (extend existing)
- Stripe Payment Link with multiple line_items

### Pattern 3: Cart Abandonment Recovery

Recovers 25-40% of abandoned carts via WhatsApp (vs 2-3% email CTR).

```
[Shopify Webhook] Cart abandoned (45 min timeout)
        |
        v
[WhatsApp Template]
  "Hi {name}! You left {product} in your cart.
   Ready to complete your purchase?"
   [Complete Order] [Need Help?]
        |
        v
[If "Complete Order"]
  - Send existing cart link or regenerate payment link
        |
        v
[If "Need Help?"]
  - Route to AI agent for assistance
  - Answer questions, offer alternatives
        |
        v
[If No Response - 12 hours]
  - Send follow-up with incentive
  "Still thinking? Here's 10% off: {DISCOUNT_LINK}"
```

**Key metrics:**
- WhatsApp: 98% open rate, 30%+ CTR
- Email: 20% open rate, 2-3% CTR
- Recovery rate: 25-40% for WhatsApp vs 5-10% email

**Implementation for Agentic:**
- Webhook trigger from e-commerce platform
- Condition node for response handling
- WhatsApp template messages (pre-approved)
- Scheduled follow-up via workflow delay

### Pattern 4: Quote Generation for Services

For insurance, professional services, custom products.

```
[Inbound Inquiry] Via WhatsApp, webhook, or form
        |
        v
[Structured Data Collection]
  - WhatsApp Flows: Multi-screen form within chat
  - AI conversation: Natural language extraction
        |
        v
[Quote Calculation]
  - HTTP Request to pricing engine/API
  - AI Extract node for structured data
  - Business rules via Switch/Condition nodes
        |
        v
[Quote Presentation]
  - Generate PDF quote (optional)
  - Summary message with key terms
  - Payment link for deposit/full payment
        |
        v
[Follow-up Automation]
  - If no response in 24h: reminder
  - If questions: AI agent handles
  - If accepted: trigger onboarding workflow
```

**Insurance-specific flow (validated use case):**
1. Customer: "I need health insurance"
2. Bot: "I can help! Let me ask a few questions..."
3. Collect: Age, coverage type, pre-existing conditions, budget
4. Calculate: Pull rates from underwriting API
5. Present: "Based on your needs, here are your options..."
6. Close: Payment link for first premium

---

## Channel Capabilities

### WhatsApp Business API

**Current capabilities (relevant for commerce):**

| Feature | Availability | Notes |
|---------|-------------|-------|
| Text messages | Global | Free-form within 24h window |
| Template messages | Global | Pre-approved, business-initiated |
| Interactive buttons | Global | Up to 3 quick replies OR 2 CTAs |
| List messages | Global | Up to 10 options in menu |
| Product messages | Global | Requires Meta Catalog |
| Multi-product messages | Global | Up to 30 products |
| Catalog API | Global | Sync with Meta Commerce Manager |
| WhatsApp Flows | Global | Multi-screen forms in-app |
| WhatsApp Payments | Brazil, India, Singapore only | Native UPI/card payments |
| Click-to-WhatsApp ads | Global | Free 72h conversation window |

**Limitations:**

| Limitation | Impact | Mitigation |
|------------|--------|------------|
| 24-hour window | Can't message after 24h without template | Use approved templates for follow-ups |
| Template approval | 24-48h for new templates | Pre-create common templates |
| Message limits | Start at 250/day, scales with quality | Maintain high quality rating |
| Native payments | Only 3 countries | Use Stripe Payment Links instead |
| Catalog connection | Requires Meta Business Manager | One-time setup |

**Pricing (as of July 2025):**
- Per-message billing (replaced per-conversation)
- Utility templates free within 24h service window
- 72h free window for click-to-WhatsApp ad responses
- Marketing templates: varies by country ($0.01-0.10 typically)

### WhatsApp Flows

Interactive forms that keep users in WhatsApp:

**Components available:**
- Text input, number input, email field
- Radio buttons, checkboxes, dropdowns
- Date picker, time selector
- Quantity selector
- Multi-screen navigation

**Best for:**
- Lead qualification forms
- Appointment booking
- Order customization
- Feedback collection

**Limitation:** Requires WhatsApp Business API (not app), some development effort.

### Other Channels (Brief)

**Slack:** Enterprise internal commerce (procurement, approvals). Use Slack blocks for product cards, buttons for actions.

**SMS:** Fallback for payment link delivery. Lower engagement than WhatsApp but universal reach.

**Web chat:** Higher complexity, lower engagement than WhatsApp. Consider for website visitors who prefer not to use WhatsApp.

---

## Payment Integrations

### Stripe (Recommended)

**Why Stripe:**
- Best developer experience
- Payment Links require minimal code
- Handles compliance, fraud, disputes
- Works globally (135+ currencies)
- Webhook-based fulfillment

#### Stripe Payment Links (Simplest - Recommended for v2.0)

Create payment links programmatically and send via chat.

```elixir
# Conceptual Elixir implementation
def create_payment_link(line_items, metadata) do
  Req.post!("https://api.stripe.com/v1/payment_links",
    auth: {:bearer, stripe_secret_key()},
    form: [
      {"line_items[0][price]", price_id},
      {"line_items[0][quantity]", 1},
      {"after_completion[type]", "redirect"},
      {"after_completion[redirect][url]", success_url},
      {"metadata[conversation_id]", conversation_id},
      {"metadata[customer_phone]", phone_number}
    ]
  )
end
```

**Key features:**
- Up to 20 line items per link
- Metadata for tracking (conversation_id, customer info)
- After-completion redirect or hosted confirmation
- Automatic invoice generation
- Webhook: `checkout.session.completed`

**API Reference:** https://docs.stripe.com/api/payment-link/create

#### Stripe Checkout Sessions (More Control)

For dynamic pricing, custom fields, or subscription setup.

```
POST /v1/checkout/sessions
- line_items or price_data for dynamic amounts
- customer_email for pre-fill
- success_url, cancel_url
- billing_address_collection
- shipping_address_collection
```

**When to use instead of Payment Links:**
- Need to collect shipping address
- Dynamic pricing (quotes, custom amounts)
- Subscription products
- Multiple currencies per transaction

#### Stripe Connect (Marketplaces - Defer)

For platforms where payments go to multiple parties:
- Onboard sellers as "connected accounts"
- Split payments automatically
- Handle payouts to sellers

**Recommendation:** Defer to v2.1+. Adds significant complexity. Focus on direct payments first.

### Alternative Payment Options

| Provider | When to Use | Complexity |
|----------|-------------|------------|
| PayPal | Customer preference, buyer protection | Medium |
| Shopify Payments | Already on Shopify | Low (use existing) |
| Razorpay | India-focused, UPI support | Medium |
| Square | US retail, in-person + online | Medium |

**Recommendation:** Start with Stripe Payment Links. Add PayPal as optional credential if customer demand.

---

## CRM Integration Patterns

### Lead Capture to CRM

```
[Conversation] Lead qualified via WhatsApp
        |
        v
[Data Extraction] AI Extract node pulls:
  - Name, email, phone
  - Company, role
  - Budget, timeline
  - Pain points
        |
        v
[CRM Sync] HTTP Request to:
  - HubSpot: POST /crm/v3/objects/contacts
  - Salesforce: POST /services/data/vXX.X/sobjects/Lead
  - Custom: POST /api/leads
        |
        v
[Workflow Trigger] Based on lead score:
  - High: Notify sales, book meeting
  - Medium: Add to nurture sequence
  - Low: Add to newsletter
```

### HubSpot Integration

```
# Create contact
POST https://api.hubapi.com/crm/v3/objects/contacts
{
  "properties": {
    "email": "customer@example.com",
    "firstname": "John",
    "lastname": "Doe",
    "phone": "+1234567890",
    "lifecyclestage": "lead",
    "hs_lead_status": "NEW"
  }
}

# Create deal
POST https://api.hubapi.com/crm/v3/objects/deals
{
  "properties": {
    "dealname": "Insurance Quote - John Doe",
    "amount": "1200",
    "pipeline": "default",
    "dealstage": "qualifiedtobuy"
  }
}
```

### Salesforce Integration

```
# Create lead
POST /services/data/v58.0/sobjects/Lead
{
  "FirstName": "John",
  "LastName": "Doe",
  "Email": "customer@example.com",
  "Phone": "+1234567890",
  "Company": "Acme Inc",
  "LeadSource": "WhatsApp",
  "Status": "New"
}
```

**Implementation for Agentic:**
- Use existing HTTP Request node
- Add pre-built CRM templates (HubSpot, Salesforce)
- Credential storage for API keys/OAuth tokens
- AI Extract node structures conversation data for CRM fields

---

## Simple vs Complex Tradeoffs

| Use Case | Simple Approach | Complex Approach | Recommendation |
|----------|-----------------|------------------|----------------|
| **Payment collection** | Stripe Payment Link | Embedded checkout, native payments | **Simple** - Payment Links work globally, trusted UI |
| **Product browsing** | Multi-product WhatsApp messages | Full catalog with search/filters | **Simple** - Start with curated selections |
| **Lead qualification** | AI conversation with BANT | WhatsApp Flows with conditional logic | **Simple first** - AI handles variety better |
| **Cart management** | Session-based in conversation memory | Persistent cart with database | **Simple** - Memory sufficient for single-session |
| **Abandoned cart** | Template message + link | Multi-touch sequence with incentives | **Medium** - Single follow-up, then human |
| **Quote generation** | HTTP to pricing API + Payment Link | PDF generation, e-signature, complex approval | **Simple** - PDF/signatures add friction |
| **CRM sync** | HTTP Request to CRM API | Full bidirectional sync | **Simple** - One-way push sufficient |
| **Human handoff** | Notify via Slack/email with context | Real-time agent takeover in same channel | **Medium** - Notification often sufficient |

### What Works

1. **Payment Links over embedded checkout** - Customers trust Stripe's hosted page. No PCI compliance burden.

2. **AI qualification over rigid flows** - Natural conversation handles edge cases better than decision trees.

3. **Single follow-up over drip sequences** - One well-timed WhatsApp message beats 5 emails.

4. **Conversation memory over persistent cart** - For single-session commerce, memory is sufficient.

5. **Product highlights over full catalog** - Curated "top 5 for you" beats browsing 500 products in chat.

### What's Overcomplicated

1. **Native WhatsApp Payments** - Only 3 countries, complex setup. Use Payment Links instead.

2. **Full Shopify storefront in chat** - Diminishing returns. Send them to web for complex browsing.

3. **Multi-party payments (Connect)** - Defer until marketplace use case proven.

4. **Complex approval workflows** - Start with simple quote + payment. Add approvals only if needed.

5. **Real-time inventory in chat** - "Limited stock" messaging works. Real-time counts rarely needed.

---

## Recommended Scope for v2.0

### Phase 1: Payment Links (Build First)

**Capability:** Generate Stripe Payment Links from workflow nodes.

**Implementation:**
1. Stripe credential type (API key storage)
2. "Create Payment Link" node or HTTP template
3. Webhook trigger for `checkout.session.completed`
4. Pass Payment Link URL to WhatsApp/SMS nodes

**Effort:** Low (HTTP-based, extends existing patterns)

**Value:** Enables all commerce flows immediately

### Phase 2: Commerce-Aware AI Agent

**Capability:** AI agents that understand commerce context.

**Implementation:**
1. Tool: `create_payment_link(amount, description, metadata)`
2. Tool: `check_order_status(order_id)`
3. Tool: `get_product_info(query)`
4. Lead qualification prompts in template library

**Effort:** Medium (extend existing agent/tool system)

**Value:** Autonomous commerce conversations

### Phase 3: Catalog Integration

**Capability:** Connect product catalogs for AI-powered recommendations.

**Implementation:**
1. Shopify integration (OAuth + REST API)
2. Product search tool for AI agents
3. WhatsApp multi-product message support (extend node)
4. Cart state in conversation memory

**Effort:** Medium-High (new integration)

**Value:** E-commerce use cases

### Phase 4: CRM Templates (Build Alongside)

**Capability:** Push qualified leads to CRM systems.

**Implementation:**
1. HubSpot credential type + HTTP templates
2. Salesforce credential type + HTTP templates
3. AI Extract patterns for lead data structuring

**Effort:** Low (HTTP templates, existing patterns)

**Value:** Complete lead-to-sale flow

### Defer to v2.1+

- **Stripe Connect** - Marketplace payments
- **Native WhatsApp Payments** - Limited geography
- **WhatsApp Flows builder** - Complex, low priority
- **Bidirectional CRM sync** - One-way sufficient initially
- **PDF quote generation** - Nice-to-have, not blocking

---

## Anti-Patterns to Avoid

### 1. Building a Storefront in Chat

**Mistake:** Recreating full e-commerce browsing experience in WhatsApp.

**Why it fails:** Chat is good for guided discovery, not open browsing. Users get frustrated scrolling through products.

**Instead:** Use AI to recommend 3-5 relevant products based on conversation. Send to web for full catalog browsing.

### 2. Complex In-Chat Checkout

**Mistake:** Collecting payment details, shipping address, all in chat.

**Why it fails:** Security concerns, input errors, poor UX. Users don't trust typing card numbers in chat.

**Instead:** Generate Payment Link with pre-filled data. Checkout happens on Stripe's trusted page.

### 3. Ignoring the 24-Hour Window

**Mistake:** Assuming you can message customers anytime.

**Why it fails:** WhatsApp blocks messages after 24h without template. Campaigns fail silently.

**Instead:** Use approved templates for all business-initiated messages. Track window expiry.

### 4. Over-Automating Human Decisions

**Mistake:** Letting AI close high-value sales without human review.

**Why it fails:** Complex sales need human judgment. Errors are expensive.

**Instead:** AI qualifies and prepares, human reviews and closes for high-value transactions.

### 5. No Escape to Human

**Mistake:** Chatbot loops with no way to reach a person.

**Why it fails:** Frustrates customers, damages brand, loses sales.

**Instead:** Always offer "Talk to a person" option. AI should recognize frustration signals.

---

## Integration Architecture for Agentic

Given existing capabilities (WhatsApp, AI Agents, HTTP, webhooks), here's how commerce fits:

```
                    [Inbound Channels]
                           |
        +------------------+------------------+
        |                  |                  |
   [WhatsApp]          [Webhook]          [Email]
        |                  |                  |
        +------------------+------------------+
                           |
                    [Conversation Server]
                    (existing memory system)
                           |
                    [AI Agent Node]
                    (tool-calling)
                           |
        +------------------+------------------+
        |                  |                  |
  [Lead Qualify]    [Product Search]   [Quote Calc]
   (conversation)   (Catalog API)      (Pricing API)
        |                  |                  |
        +------------------+------------------+
                           |
                    [Commerce Tools]
                           |
        +------------------+------------------+
        |                  |                  |
  [Payment Link]      [CRM Sync]       [Notification]
  (Stripe API)      (HubSpot/SF)      (Slack/Email)
                           |
                    [Webhook Triggers]
                    (payment complete)
                           |
                    [Fulfillment Flow]
                    (order processing)
```

**Key architectural decisions:**
1. Payment Links via HTTP (no Stripe SDK needed)
2. Catalog as external API, not stored in Agentic
3. Cart state in conversation memory (ephemeral)
4. CRM sync as workflow step, not real-time integration
5. Fulfillment triggered by webhook, not polling

---

## Sources

### WhatsApp Business API
- [WhatsApp Business Platform](https://business.whatsapp.com/products/business-platform)
- [WhatsApp Commerce Trends 2025](https://www.interakt.shop/whatsapp-business-api/whatsapp-commerce-trends-2025/)
- [WhatsApp API Pricing 2026](https://respond.io/blog/whatsapp-business-api-pricing)
- [WhatsApp Flows Guide](https://www.wuseller.com/blog/whatsapp-flows-in-2025-what-they-are-and-12-high-converting-use-cases/)
- [WhatsApp 24-Hour Rule](https://www.delightchat.io/help-center/whatsapp-business-api-24-hour-rule)
- [WhatsApp Catalog API](https://zixflow.com/blog/whatsapp-catalog-api-for-ecommerce/)

### Stripe Integration
- [Stripe Payment Links API](https://docs.stripe.com/payment-links/api)
- [Stripe Payment Link Create](https://docs.stripe.com/api/payment-link/create)
- [Stripe Connect Overview](https://docs.stripe.com/connect)
- [Stripe Agentic Commerce Protocol](https://stripe.com/newsroom/news/stripe-openai-instant-checkout)

### Conversational Commerce Patterns
- [Lead Generation Chatbot Guide](https://www.salesforce.com/marketing/lead-generation-guide/chatbot/)
- [Chatbot Sales Funnel](https://www.warmly.ai/p/blog/chatbot-sales-funnel)
- [How Chatbots Qualify Leads](https://www.gptbots.ai/blog/how-do-chatbots-qualify-leads)
- [Insurance Chatbots](https://www.verloop.io/blog/whatsapp-chatbots-for-insurance/)
- [WhatsApp Abandoned Cart Recovery](https://m.aisensy.com/blog/recover-abandoned-carts-with-whatsapp/)

### CRM Integration
- [HubSpot Chatbot Builder](https://www.hubspot.com/products/crm/chatbot-builder)
- [SleekFlow HubSpot Integration](https://sleekflow.io/channels/hubspot)

### Pitfalls
- [Common Chatbot Mistakes](https://www.chatbot.com/blog/common-chatbot-mistakes/)
- [Chatbot Marketing Mistakes](https://www.wordstream.com/blog/ws/2018/09/14/chatbot-marketing)

---

## Confidence Assessment

| Area | Confidence | Reason |
|------|------------|--------|
| Payment Links pattern | HIGH | Official Stripe docs, widely validated |
| WhatsApp capabilities | HIGH | Official Meta docs, multiple sources |
| Lead qualification flows | MEDIUM-HIGH | Multiple sources, validated patterns |
| Cart abandonment metrics | MEDIUM | Vendor-reported, may vary |
| WhatsApp Payments availability | HIGH | Official Meta documentation |
| CRM integration patterns | MEDIUM | Common patterns, specific APIs vary |
| Pricing (WhatsApp) | MEDIUM | Recent changes, verify current rates |

---

*Research completed: 2026-01-25*
