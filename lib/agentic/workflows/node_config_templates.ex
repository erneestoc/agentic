defmodule Agentic.Workflows.NodeConfigTemplates do
  @moduledoc """
  Pre-filled configuration templates for node types.

  Provides common configuration presets that users can select to quickly
  configure nodes with sensible defaults for common use cases.
  """

  @templates %{
    "ai_prompt" => [
      %{
        id: "gpt4_analysis",
        name: "GPT-4 Analysis",
        description: "Analyze text with GPT-4o",
        config: %{
          model: "gpt-4o",
          temperature: 0.3,
          prompt: "Analyze the following and provide a detailed summary:\n\n{{input}}"
        }
      },
      %{
        id: "gpt4_creative",
        name: "GPT-4 Creative",
        description: "Creative writing with GPT-4o",
        config: %{
          model: "gpt-4o",
          temperature: 0.9,
          prompt: "{{input}}"
        }
      },
      %{
        id: "claude_analysis",
        name: "Claude Analysis",
        description: "Analyze with Claude Sonnet",
        config: %{
          model: "claude-3-sonnet",
          temperature: 0.2,
          prompt: "{{input}}"
        }
      },
      %{
        id: "summarize",
        name: "Summarize Text",
        description: "Create a concise summary",
        config: %{
          model: "gpt-4o-mini",
          temperature: 0.3,
          prompt:
            "Summarize the following text in 2-3 sentences, capturing the main points:\n\n{{input}}"
        }
      }
    ],
    "ai_classify" => [
      %{
        id: "sentiment",
        name: "Sentiment Analysis",
        description: "Positive/negative/neutral",
        config: %{
          categories: ["positive", "negative", "neutral"],
          instructions: "Classify the sentiment of this text."
        }
      },
      %{
        id: "intent",
        name: "Intent Detection",
        description: "Question/request/complaint/feedback",
        config: %{
          categories: ["question", "request", "complaint", "feedback"],
          instructions: "Classify the user's intent based on their message."
        }
      },
      %{
        id: "priority",
        name: "Priority Classification",
        description: "Urgent/high/medium/low",
        config: %{
          categories: ["urgent", "high", "medium", "low"],
          instructions: "Classify the priority level of this message or request."
        }
      }
    ],
    "ai_extract" => [
      %{
        id: "contact_info",
        name: "Contact Information",
        description: "Name, email, phone",
        config: %{
          fields: ~s({"name": "string", "email": "string", "phone": "string"}),
          instructions: "Extract contact information from the text."
        }
      },
      %{
        id: "order_details",
        name: "Order Details",
        description: "Order ID, items, total",
        config: %{
          fields: ~s({"order_id": "string", "items": "array", "total": "number"}),
          instructions: "Extract order details from the text."
        }
      },
      %{
        id: "address",
        name: "Address Extraction",
        description: "Street, city, state, zip",
        config: %{
          fields:
            ~s({"street": "string", "city": "string", "state": "string", "zip": "string", "country": "string"}),
          instructions: "Extract the mailing address from the text."
        }
      },
      %{
        id: "bant_qualification",
        name: "BANT Lead Qualification",
        description: "Extract Budget, Authority, Need, Timeline from conversation",
        config: %{
          fields:
            ~s({"budget": "string", "authority": "string", "need": "string", "timeline": "string", "qualified": "boolean"}),
          instructions:
            "Extract BANT (Budget, Authority, Need, Timeline) lead qualification data from the conversation text. Budget: the prospect's stated or implied budget range or willingness to pay. Authority: who makes the purchasing decision and the prospect's role in the decision. Need: the business problem, pain point, or need expressed. Timeline: when they need a solution implemented or their urgency level. Set qualified to true if at least 3 of 4 BANT criteria have clear, actionable information present in the text."
        }
      }
    ],
    "http_request" => [
      %{
        id: "json_get",
        name: "JSON GET Request",
        description: "GET with JSON headers",
        config: %{
          method: "GET",
          headers: %{"Accept" => "application/json"},
          url: "https://api.example.com/endpoint"
        }
      },
      %{
        id: "json_post",
        name: "JSON POST Request",
        description: "POST with JSON body",
        config: %{
          method: "POST",
          headers: %{"Content-Type" => "application/json", "Accept" => "application/json"},
          url: "https://api.example.com/endpoint",
          body: "{}"
        }
      },
      %{
        id: "webhook_callback",
        name: "Webhook Callback",
        description: "POST data to a webhook URL",
        config: %{
          method: "POST",
          headers: %{"Content-Type" => "application/json"},
          url: "{{callback_url}}",
          body: "{{data}}"
        }
      }
    ],
    "send_whatsapp" => [
      %{
        id: "simple_reply",
        name: "Simple Reply",
        description: "Reply to incoming message",
        config: %{
          to: "{{from}}",
          message_type: "Text",
          message: "Thank you for your message. We'll get back to you shortly."
        }
      },
      %{
        id: "confirmation",
        name: "Order Confirmation",
        description: "Confirm order received",
        config: %{
          to: "{{from}}",
          message_type: "Text",
          message: "Your order #\{{order_id}} has been received and is being processed."
        }
      },
      %{
        id: "notification",
        name: "Status Notification",
        description: "Send status update",
        config: %{
          to: "{{phone}}",
          message_type: "Text",
          message: "Status update: {{status}}"
        }
      }
    ],
    "send_email" => [
      %{
        id: "notification",
        name: "Simple Notification",
        description: "Basic notification email",
        config: %{
          subject: "Notification",
          body: "{{message}}"
        }
      },
      %{
        id: "welcome",
        name: "Welcome Email",
        description: "Welcome new user",
        config: %{
          subject: "Welcome!",
          body: "Hello {{name}},\n\nWelcome to our service. We're excited to have you on board."
        }
      },
      %{
        id: "reply",
        name: "Auto-Reply",
        description: "Automated email reply",
        config: %{
          to: "{{from}}",
          subject: "Re: {{subject}}",
          body:
            "Thank you for your email. We have received your message and will respond shortly."
        }
      }
    ],
    "agent" => [
      %{
        id: "helpful_assistant",
        name: "Helpful Assistant",
        description: "General-purpose AI assistant",
        config: %{
          model: "claude-sonnet-4-20250514",
          system_prompt:
            "You are a helpful AI assistant. Answer questions clearly and concisely.",
          temperature: 0.7,
          max_iterations: 10,
          session_scope: "isolated"
        }
      },
      %{
        id: "support_agent",
        name: "Support Agent",
        description: "Customer support assistant",
        config: %{
          model: "claude-sonnet-4-20250514",
          system_prompt:
            "You are a customer support agent. Be helpful, empathetic, and professional. Help users resolve their issues.",
          temperature: 0.5,
          max_iterations: 15,
          session_scope: "persistent"
        }
      },
      %{
        id: "data_analyst",
        name: "Data Analyst",
        description: "Analyze and process data",
        config: %{
          model: "gpt-4o",
          system_prompt:
            "You are a data analyst. Analyze the provided data and provide insights, patterns, and recommendations.",
          temperature: 0.3,
          max_iterations: 10,
          session_scope: "workflow"
        }
      }
    ],
    "mcp_tool" => [
      %{
        id: "simple_call",
        name: "Simple Tool Call",
        description: "Basic MCP tool invocation",
        config: %{
          arguments: "{}",
          timeout: 30000,
          on_error: "fail"
        }
      },
      %{
        id: "resilient_call",
        name: "Resilient Tool Call",
        description: "Continue on error",
        config: %{
          arguments: "{}",
          timeout: 60000,
          on_error: "continue"
        }
      }
    ]
  }

  @doc """
  Returns available templates for a given node type.

  ## Examples

      iex> NodeConfigTemplates.for_node_type("ai_prompt")
      [%{id: "gpt4_analysis", name: "GPT-4 Analysis", ...}, ...]

      iex> NodeConfigTemplates.for_node_type("unknown")
      []
  """
  def for_node_type(type), do: Map.get(@templates, type, [])

  @doc """
  Returns all templates organized by node type.
  """
  def all, do: @templates

  @doc """
  Returns a specific template by node type and template ID.

  ## Examples

      iex> NodeConfigTemplates.get("ai_prompt", "gpt4_analysis")
      %{id: "gpt4_analysis", name: "GPT-4 Analysis", ...}

      iex> NodeConfigTemplates.get("ai_prompt", "nonexistent")
      nil
  """
  def get(node_type, template_id) do
    node_type
    |> for_node_type()
    |> Enum.find(&(&1.id == template_id))
  end

  @doc """
  Returns all node types that have templates defined.
  """
  def node_types_with_templates, do: Map.keys(@templates)
end
