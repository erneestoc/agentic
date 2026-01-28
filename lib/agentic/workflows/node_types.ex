defmodule Agentic.Workflows.NodeTypes do
  @moduledoc """
  Defines the available node types for automation workflows.

  Nodes are organized into categories:
  - **Triggers**: Start your automation (webhooks, schedules, messages)
  - **AI**: Use language models and assistants
  - **Logic**: Control flow (conditions, loops, delays)
  - **Transform**: Manipulate and process data
  - **Actions**: Send messages, make requests, store data
  """

  @categories %{
    trigger: %{
      label: "Triggers",
      description: "Start your automation when something happens",
      icon: "hero-bolt",
      color: "emerald"
    },
    ai: %{
      label: "AI",
      description: "Use language models and assistants",
      icon: "hero-sparkles",
      color: "purple"
    },
    logic: %{
      label: "Logic",
      description: "Control how your automation flows",
      icon: "hero-arrows-right-left",
      color: "amber"
    },
    transform: %{
      label: "Transform",
      description: "Process and reshape your data",
      icon: "hero-adjustments-horizontal",
      color: "blue"
    },
    action: %{
      label: "Actions",
      description: "Send messages, make requests, store data",
      icon: "hero-paper-airplane",
      color: "rose"
    }
  }

  @node_types %{
    # ============================================
    # TRIGGERS - Start your automation
    # ============================================
    "trigger_webhook" => %{
      label: "Webhook",
      description:
        "Trigger when an HTTP request is received. Use this to connect external services.",
      category: :trigger,
      inputs: [],
      outputs: ["data"],
      config_schema: %{
        method: %{
          type: :select,
          label: "HTTP Method",
          description: "Which HTTP methods to accept",
          options: ["GET", "POST", "PUT", "ANY"],
          default: "POST"
        }
      },
      defaults: %{
        name: "Webhook Trigger"
      }
    },
    "trigger_schedule" => %{
      label: "Schedule",
      description: "Run on a schedule (hourly, daily, weekly, or custom cron).",
      category: :trigger,
      inputs: [],
      outputs: ["trigger"],
      config_schema: %{
        schedule_type: %{
          type: :select,
          label: "Frequency",
          description: "How often to run",
          options: ["Every hour", "Every day", "Every week", "Custom cron"],
          default: "Every day"
        },
        cron: %{
          type: :string,
          label: "Cron Expression",
          description: "Custom cron (e.g., '0 9 * * 1-5' for weekdays at 9am)",
          default: "0 9 * * *",
          show_when: %{field: "schedule_type", value: "Custom cron"}
        },
        timezone: %{
          type: :string,
          label: "Timezone",
          default: "UTC"
        }
      },
      defaults: %{
        name: "Daily Schedule"
      }
    },
    "trigger_whatsapp" => %{
      label: "WhatsApp Message",
      description: "Trigger when a WhatsApp message is received.",
      category: :trigger,
      inputs: [],
      outputs: ["message"],
      config_schema: %{
        integration_id: %{
          type: :select,
          label: "WhatsApp Connection",
          description: "Which WhatsApp account to listen to",
          dynamic: :whatsapp_integrations
        },
        message_types: %{
          type: :multiselect,
          label: "Message Types",
          description: "Which types of messages to trigger on",
          options: ["text", "image", "document", "audio", "location"],
          default: ["text"]
        }
      },
      defaults: %{
        name: "WhatsApp Trigger"
      }
    },
    "trigger_email" => %{
      label: "Email Received",
      description: "Trigger when an email arrives in a connected inbox.",
      category: :trigger,
      inputs: [],
      outputs: ["email"],
      config_schema: %{
        inbox_id: %{
          type: :select,
          label: "Email Inbox",
          description: "Which inbox to monitor",
          dynamic: :email_inboxes
        },
        filter_subject: %{
          type: :string,
          label: "Subject Contains",
          description: "Only trigger if subject contains this text (optional)",
          default: ""
        }
      },
      defaults: %{
        name: "Email Trigger"
      }
    },
    "trigger_stripe" => %{
      label: "Stripe Payment",
      description: "Trigger when a Stripe checkout session completes. Receives payment details.",
      category: :trigger,
      inputs: [],
      outputs: ["payment"],
      config_schema: %{
        credential_id: %{
          type: :select,
          label: "Stripe Credentials",
          description: "Which Stripe account to listen for payments from",
          dynamic: :stripe_credentials,
          required: true
        }
      },
      defaults: %{
        name: "Stripe Payment Trigger"
      }
    },

    # ============================================
    # AI - Language models and assistants
    # ============================================
    "ai_prompt" => %{
      label: "AI Prompt",
      description:
        "Send a prompt to an AI model and get a response. Great for text generation, analysis, or extraction.",
      category: :ai,
      inputs: ["input"],
      outputs: ["response", "error"],
      config_schema: %{
        prompt: %{
          type: :textarea,
          label: "Prompt",
          description: "The prompt to send. Use {{input}} to include incoming data.",
          default: "Analyze the following and provide a summary:\n\n{{input}}",
          group: :basic
        },
        model: %{
          type: :select,
          label: "Model",
          description: "Which AI model to use",
          options: ["gpt-4o", "gpt-4o-mini", "claude-3-opus", "claude-3-sonnet"],
          default: "gpt-4o-mini",
          group: :model
        },
        temperature: %{
          type: :number,
          label: "Temperature",
          description: "Creativity level (0 = focused, 1 = creative)",
          default: 0.7,
          min: 0,
          max: 1,
          step: 0.1,
          group: :model
        }
      },
      contextual_defaults: %{
        "trigger_email" => %{
          prompt: "Analyze this email:\n\nFrom: {{from}}\nSubject: {{subject}}\n\n{{body}}"
        },
        "trigger_whatsapp" => %{
          prompt: "Respond to this message:\n\n{{message}}"
        },
        "trigger_slack" => %{
          prompt: "Respond to this Slack message:\n\n{{text}}"
        }
      },
      defaults: %{
        name: "AI Prompt"
      }
    },
    "ai_assistant" => %{
      label: "Ask Assistant",
      description:
        "Send a message to one of your configured Assistants. The assistant will use its personality and tools.",
      category: :ai,
      inputs: ["message"],
      outputs: ["response", "error"],
      config_schema: %{
        assistant_id: %{
          type: :select,
          label: "Assistant",
          description: "Which assistant to use",
          dynamic: :agents
        },
        context: %{
          type: :textarea,
          label: "Additional Context",
          description: "Extra context to provide (optional)",
          default: ""
        }
      },
      defaults: %{
        name: "Ask Assistant"
      }
    },
    "ai_extract" => %{
      label: "AI Extract",
      description:
        "Use AI to extract structured data from text. Define the fields you want to extract.",
      category: :ai,
      inputs: ["text"],
      outputs: ["data", "error"],
      config_schema: %{
        credential_id: %{
          type: :credential,
          label: "LLM Credential",
          description: "Select the AI provider for extraction (leave empty for default)",
          required: false,
          group: :basic
        },
        model: %{
          type: :string,
          label: "Model",
          description: "Model name (e.g. gpt-4o-mini, claude-sonnet-4-20250514)",
          default: "gpt-4o-mini",
          required: false,
          group: :basic
        },
        fields: %{
          type: :json,
          label: "Fields to Extract",
          description: "Define the data structure to extract",
          default: ~s({"name": "string", "email": "string", "phone": "string"}),
          group: :basic
        },
        instructions: %{
          type: :textarea,
          label: "Instructions",
          description: "Additional instructions for extraction",
          default:
            "Extract the following information from the text. Return null for missing fields.",
          group: :basic
        }
      },
      defaults: %{
        name: "Extract Data with AI"
      }
    },
    "ai_classify" => %{
      label: "AI Classify",
      description:
        "Use AI to classify text into categories. Great for routing, sentiment analysis, or intent detection.",
      category: :ai,
      inputs: ["text"],
      outputs: ["category", "confidence"],
      config_schema: %{
        categories: %{
          type: :tags,
          label: "Categories",
          description: "The possible categories to classify into",
          default: ["positive", "negative", "neutral"],
          group: :basic
        },
        instructions: %{
          type: :textarea,
          label: "Classification Instructions",
          description: "How to classify the text",
          default: "Classify the sentiment of this text.",
          group: :basic
        }
      },
      defaults: %{
        name: "Classify Text"
      }
    },
    "agent" => %{
      label: "AI Agent",
      description:
        "Autonomous AI agent that can use tools and maintain conversation context. Runs a ReAct-style loop to reason and act.",
      category: :ai,
      inputs: ["input"],
      outputs: ["response", "error"],
      config_schema: %{
        credential_id: %{
          type: :select,
          label: "LLM Credential",
          description: "Which LLM provider credential to use",
          dynamic: :llm_credentials,
          required: true,
          group: :basic
        },
        model: %{
          type: :string,
          label: "Model",
          description: "Model name to use",
          default: "claude-sonnet-4-20250514",
          group: :model
        },
        system_prompt: %{
          type: :textarea,
          label: "System Prompt",
          description: "Instructions for the agent's behavior and capabilities",
          default:
            "You are a helpful AI assistant. Use the available tools to help the user accomplish their task.",
          group: :basic
        },
        tools: %{
          type: :json,
          label: "Tools",
          description: "List of tool configurations available to the agent",
          default: "[]",
          group: :advanced
        },
        max_iterations: %{
          type: :number,
          label: "Max Iterations",
          description: "Maximum number of reason-act-observe cycles",
          default: 10,
          min: 1,
          max: 100,
          group: :advanced
        },
        cost_cap_tokens: %{
          type: :number,
          label: "Token Limit",
          description: "Maximum tokens before stopping (optional)",
          default: nil,
          group: :advanced
        },
        temperature: %{
          type: :number,
          label: "Temperature",
          description: "Creativity level (0 = focused, 1 = creative)",
          default: 0.7,
          min: 0,
          max: 2,
          step: 0.1,
          group: :model
        },
        session_scope: %{
          type: :select,
          label: "Memory Scope",
          description: "How to handle conversation history",
          options: ["isolated", "persistent", "workflow"],
          default: "isolated",
          group: :advanced
        },
        embedding_credential_id: %{
          type: :select,
          label: "Embedding Credential",
          description: "Credential for semantic search (optional)",
          dynamic: :embedding_credentials,
          group: :advanced
        },
        include_history: %{
          type: :boolean,
          label: "Include Semantic History",
          description: "Search for relevant past conversations",
          default: false,
          group: :advanced
        },
        history_limit: %{
          type: :number,
          label: "History Limit",
          description: "Maximum relevant messages to include",
          default: 5,
          min: 1,
          max: 20,
          group: :advanced
        }
      },
      defaults: %{
        name: "AI Agent"
      }
    },
    "mcp_tool" => %{
      label: "MCP Tool",
      description: "Call a tool from an MCP server. Connect to external services and APIs.",
      category: :action,
      inputs: ["input"],
      outputs: ["result", "error"],
      config_schema: %{
        server_id: %{
          type: :select,
          label: "MCP Server",
          description: "Which MCP server to use",
          dynamic: :mcp_servers,
          group: :basic
        },
        tool_name: %{
          type: :select,
          label: "Tool",
          description: "Which tool to call (refresh to see available tools)",
          dynamic: :mcp_tools,
          group: :basic
        },
        arguments: %{
          type: :json,
          label: "Arguments",
          description: "Tool arguments as JSON. Use {{variable}} for dynamic values.",
          default: "{}",
          group: :basic
        },
        timeout: %{
          type: :number,
          label: "Timeout (ms)",
          description: "How long to wait for tool response",
          default: 30000,
          min: 1000,
          max: 300_000,
          group: :advanced
        },
        on_error: %{
          type: :select,
          label: "On Error",
          description: "What to do if the tool call fails",
          options: ["fail", "continue"],
          default: "fail",
          group: :error_handling
        }
      },
      defaults: %{
        name: "MCP Tool"
      }
    },

    # ============================================
    # LOGIC - Control flow
    # ============================================
    "condition" => %{
      label: "If/Else",
      description:
        "Branch your automation based on a condition. Route data down different paths.",
      category: :logic,
      inputs: ["input"],
      outputs: ["true", "false"],
      config_schema: %{
        field: %{
          type: :string,
          label: "Field to Check",
          description: "The data field to evaluate (e.g., 'status', 'amount', 'message.type')",
          default: "status"
        },
        operator: %{
          type: :select,
          label: "Operator",
          options: [
            {"equals", "=="},
            {"not equals", "!="},
            {"greater than", ">"},
            {"less than", "<"},
            {"contains", "contains"},
            {"is empty", "empty"},
            {"is not empty", "not_empty"}
          ],
          default: "=="
        },
        value: %{
          type: :string,
          label: "Value",
          description: "The value to compare against",
          default: ""
        }
      },
      defaults: %{
        name: "If/Else"
      }
    },
    "switch" => %{
      label: "Switch",
      description: "Route to different paths based on a value. Like a multi-way if/else.",
      category: :logic,
      inputs: ["input"],
      outputs: ["default"],
      config_schema: %{
        field: %{
          type: :string,
          label: "Field to Check",
          description: "The data field to switch on",
          default: "type"
        },
        cases: %{
          type: :keyvalue,
          label: "Cases",
          description: "Value → Output mappings",
          default: %{"option_a" => "output_a", "option_b" => "output_b"}
        }
      },
      defaults: %{
        name: "Switch"
      }
    },
    "loop" => %{
      label: "Loop",
      description: "Iterate over a list of items. Each item is processed individually.",
      category: :logic,
      inputs: ["items"],
      outputs: ["item", "completed"],
      config_schema: %{
        items_path: %{
          type: :string,
          label: "Items Field",
          description: "Path to the array to iterate (e.g., 'data.results')",
          default: "items"
        },
        max_iterations: %{
          type: :number,
          label: "Max Iterations",
          description: "Safety limit to prevent infinite loops",
          default: 100
        }
      },
      defaults: %{
        name: "Loop"
      }
    },
    "delay" => %{
      label: "Wait",
      description: "Pause the automation for a specified time.",
      category: :logic,
      inputs: ["input"],
      outputs: ["output"],
      config_schema: %{
        delay_type: %{
          type: :select,
          label: "Wait For",
          options: ["Seconds", "Minutes", "Hours", "Until time"],
          default: "Seconds"
        },
        duration: %{
          type: :number,
          label: "Duration",
          description: "How long to wait",
          default: 5
        }
      },
      defaults: %{
        name: "Wait"
      }
    },
    "filter" => %{
      label: "Filter",
      description: "Filter items in a list based on a condition. Only matching items continue.",
      category: :logic,
      inputs: ["items"],
      outputs: ["filtered", "rejected"],
      config_schema: %{
        field: %{
          type: :string,
          label: "Field to Check",
          default: "status"
        },
        operator: %{
          type: :select,
          label: "Condition",
          options: ["equals", "not equals", "contains", "greater than", "less than"],
          default: "equals"
        },
        value: %{
          type: :string,
          label: "Value",
          default: ""
        }
      },
      defaults: %{
        name: "Filter"
      }
    },

    # ============================================
    # TRANSFORM - Data processing
    # ============================================
    "transform_data" => %{
      label: "Transform",
      description:
        "Reshape data using a simple mapping. Rename fields, extract values, or restructure data.",
      category: :transform,
      inputs: ["input"],
      outputs: ["output"],
      config_schema: %{
        mapping: %{
          type: :keyvalue,
          label: "Field Mapping",
          description: "Map output fields to input values (e.g., 'name' → 'user.full_name')",
          default: %{"result" => "input.data"}
        }
      },
      defaults: %{
        name: "Transform Data"
      }
    },
    "code" => %{
      label: "Run Code",
      description: "Run custom JavaScript code for complex transformations.",
      category: :transform,
      inputs: ["input"],
      outputs: ["output", "error"],
      config_schema: %{
        code: %{
          type: :code,
          label: "JavaScript Code",
          language: "javascript",
          description: "Write JavaScript. Use 'input' variable and return the result.",
          default:
            "// Transform the input\nconst result = {\n  processed: true,\n  data: input\n};\nreturn result;"
        }
      },
      defaults: %{
        name: "Run Code"
      }
    },
    "parse_json" => %{
      label: "Parse JSON",
      description: "Parse a JSON string into structured data.",
      category: :transform,
      inputs: ["input"],
      outputs: ["data", "error"],
      config_schema: %{
        path: %{
          type: :string,
          label: "Extract Path",
          description: "JSONPath to extract specific data (optional, e.g., '$.data.items')",
          default: ""
        }
      },
      defaults: %{
        name: "Parse JSON"
      }
    },
    "extract_text" => %{
      label: "Extract Text",
      description: "Extract text from documents (PDFs and images) using LLM vision.",
      category: :ai,
      inputs: ["document"],
      outputs: ["text", "pages", "data", "metadata"],
      config_schema: %{
        credential_id: %{
          type: :credential,
          label: "LLM Credential",
          description: "LLM provider credential (Anthropic or OpenAI)",
          required: true
        },
        document_url: %{
          type: :text,
          label: "Document URL",
          description: "URL to download document from. Supports {{context.field}} templates.",
          placeholder: "{{trigger.document_url}}"
        },
        document_path: %{
          type: :text,
          label: "Document Path",
          description: "Path to document in context (e.g., attachments.0.data)",
          placeholder: "attachments.0.data"
        },
        output_mode: %{
          type: :select,
          label: "Output Mode",
          description: "How to structure the extracted text",
          options: [
            %{value: "plain_text", label: "Plain Text"},
            %{value: "by_page", label: "Structured by Page"},
            %{value: "json_schema", label: "JSON Schema"}
          ],
          default: "plain_text"
        },
        schema: %{
          type: :json,
          label: "Output Schema",
          description: "JSON schema for structured extraction (only for JSON Schema mode)",
          placeholder: ~s({"name": "string", "date": "string"})
        },
        on_error: %{
          type: :select,
          label: "On Error",
          description: "What to do if extraction fails",
          options: [
            %{value: "fail", label: "Fail workflow"},
            %{value: "continue", label: "Continue with empty result"}
          ],
          default: "fail"
        }
      },
      defaults: %{
        name: "Extract Text"
      }
    },
    "merge" => %{
      label: "Merge",
      description: "Combine data from multiple inputs into one object.",
      category: :transform,
      inputs: ["input_a", "input_b"],
      outputs: ["merged"],
      config_schema: %{
        strategy: %{
          type: :select,
          label: "Merge Strategy",
          description: "How to handle conflicting keys",
          options: ["Overwrite", "Keep first", "Combine arrays"],
          default: "Overwrite"
        }
      },
      defaults: %{
        name: "Merge Data"
      }
    },

    # ============================================
    # ACTIONS - Output and side effects
    # ============================================
    "http_request" => %{
      label: "HTTP Request",
      description: "Make an HTTP request to any API. Send data and receive responses.",
      category: :action,
      inputs: ["trigger"],
      outputs: ["response", "error"],
      config_schema: %{
        method: %{
          type: :select,
          label: "Method",
          options: ["GET", "POST", "PUT", "PATCH", "DELETE"],
          default: "GET",
          group: :basic
        },
        url: %{
          type: :string,
          label: "URL",
          description: "The endpoint URL. Use {{variable}} for dynamic values.",
          default: "https://api.example.com/endpoint",
          group: :basic
        },
        headers: %{
          type: :keyvalue,
          label: "Headers",
          default: %{"Content-Type" => "application/json"},
          group: :advanced
        },
        body: %{
          type: :textarea,
          label: "Body",
          description: "Request body (for POST, PUT, PATCH)",
          default: "",
          group: :basic
        }
      },
      contextual_defaults: %{
        "trigger_webhook" => %{
          url: "{{callback_url}}",
          method: "POST"
        }
      },
      defaults: %{
        name: "HTTP Request"
      }
    },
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
          description:
            "Products to sell. Each item needs name, price, quantity. Use {{variable}} for dynamic values.",
          default: ~s([{"name": "Product", "price": 10.00, "quantity": 1}]),
          group: :basic
        },
        currency: %{
          type: :select,
          label: "Currency",
          options: ["usd", "eur", "gbp", "mxn", "cad", "aud", "jpy"],
          default: "usd",
          group: :basic
        },
        metadata: %{
          type: :keyvalue,
          label: "Metadata",
          description:
            "Key-value pairs attached to the payment link. Use {{variable}} for dynamic values.",
          default: %{},
          group: :advanced
        },
        success_url: %{
          type: :string,
          label: "Success URL",
          description: "Redirect URL after successful payment (optional)",
          default: "",
          group: :advanced
        }
      },
      defaults: %{
        name: "Create Payment Link"
      }
    },
    "send_whatsapp" => %{
      label: "Send WhatsApp",
      description: "Send a WhatsApp message to a phone number or reply to a conversation.",
      category: :action,
      inputs: ["trigger"],
      outputs: ["success", "error"],
      config_schema: %{
        integration_id: %{
          type: :select,
          label: "WhatsApp Connection",
          dynamic: :whatsapp_integrations,
          group: :basic
        },
        to: %{
          type: :string,
          label: "Recipient",
          description:
            "Phone number with country code (e.g., +1234567890) or use {{from}} to reply",
          default: "{{from}}",
          group: :basic
        },
        message_type: %{
          type: :select,
          label: "Message Type",
          options: ["Text", "Template", "Media"],
          default: "Text",
          group: :basic
        },
        message: %{
          type: :textarea,
          label: "Message",
          default: "Hello! This is an automated message.",
          group: :basic
        }
      },
      contextual_defaults: %{
        "trigger_whatsapp" => %{to: "{{from}}"},
        "ai_extract" => %{to: "{{phone}}"}
      },
      defaults: %{
        name: "Send WhatsApp"
      }
    },
    "send_email" => %{
      label: "Send Email",
      description: "Send an email to one or more recipients.",
      category: :action,
      inputs: ["trigger"],
      outputs: ["success", "error"],
      config_schema: %{
        to: %{
          type: :string,
          label: "To",
          description: "Recipient email(s), comma-separated",
          default: "",
          group: :basic
        },
        subject: %{
          type: :string,
          label: "Subject",
          default: "",
          group: :basic
        },
        body: %{
          type: :textarea,
          label: "Body",
          description: "Email content. Use {{variable}} for dynamic values.",
          default: "",
          group: :basic
        },
        reply_to: %{
          type: :string,
          label: "Reply-To",
          description: "Optional reply-to address",
          default: "",
          group: :advanced
        }
      },
      contextual_defaults: %{
        "trigger_email" => %{to: "{{from}}", subject: "Re: {{subject}}"},
        "ai_extract" => %{to: "{{email}}", body: "Hello {{name}},\n\n"}
      },
      defaults: %{
        name: "Send Email"
      }
    },
    "store_data" => %{
      label: "Store Data",
      description: "Save data for later use in this automation or in other automations.",
      category: :action,
      inputs: ["data"],
      outputs: ["success", "error"],
      config_schema: %{
        storage: %{
          type: :select,
          label: "Storage",
          options: ["Workflow context", "Database", "File"],
          default: "Workflow context"
        },
        key: %{
          type: :string,
          label: "Key/Name",
          description: "Identifier for this data",
          default: "my_data"
        }
      },
      defaults: %{
        name: "Store Data"
      }
    },
    "respond" => %{
      label: "Respond",
      description: "Send a response back to the trigger (for webhooks).",
      category: :action,
      inputs: ["data"],
      outputs: [],
      config_schema: %{
        status: %{
          type: :number,
          label: "HTTP Status",
          default: 200
        },
        body: %{
          type: :textarea,
          label: "Response Body",
          description: "JSON response to send back",
          default: ~s({"success": true, "data": {{input}}})
        }
      },
      defaults: %{
        name: "Send Response"
      }
    }
  }

  @doc """
  Returns all category definitions with metadata.
  """
  def categories, do: @categories

  @doc """
  Returns category order for display.
  """
  def category_order, do: [:trigger, :ai, :logic, :transform, :action]

  @doc """
  Returns all available node types.
  """
  def all, do: @node_types

  @doc """
  Gets a specific node type definition.
  """
  def get(type), do: Map.get(@node_types, type)

  @doc """
  Checks if a node type is valid.
  """
  def valid_type?(type), do: Map.has_key?(@node_types, type)

  @doc """
  Returns node types grouped by category.
  """
  def by_category do
    @node_types
    |> Enum.group_by(fn {_type, config} -> config.category end)
    |> Enum.map(fn {category, types} ->
      {category, Enum.sort_by(types, fn {_type, config} -> config.label end)}
    end)
    |> Enum.into(%{})
  end

  @doc """
  Returns node types for a specific category.
  """
  def for_category(category) do
    @node_types
    |> Enum.filter(fn {_type, config} -> config.category == category end)
    |> Enum.sort_by(fn {_type, config} -> config.label end)
  end

  @doc """
  Returns the list of valid type strings.
  """
  def types, do: Map.keys(@node_types)

  @doc """
  Returns default config values for a node type.
  """
  def default_config(type) do
    case get(type) do
      nil ->
        %{}

      node_def ->
        node_def.config_schema
        |> Enum.map(fn {key, schema} -> {key, schema[:default]} end)
        |> Enum.filter(fn {_key, value} -> value != nil end)
        |> Enum.into(%{})
    end
  end

  @doc """
  Returns default name for a node type.
  """
  def default_name(type) do
    case get(type) do
      nil -> "Unknown"
      %{defaults: %{name: name}} -> name
      %{label: label} -> label
    end
  end

  @doc """
  Returns contextual defaults for a node type based on the prior node in the workflow.

  Contextual defaults allow node configurations to be pre-populated with
  sensible values based on the upstream node type. For example, when adding
  a send_email node after a trigger_email, the "to" field is automatically
  set to "{{from}}" to enable easy replies.

  Returns empty map if no contextual defaults defined for the combination.

  ## Examples

      iex> NodeTypes.contextual_defaults("send_email", "trigger_email")
      %{to: "{{from}}", subject: "Re: {{subject}}"}

      iex> NodeTypes.contextual_defaults("send_email", "unknown")
      %{}
  """
  def contextual_defaults(node_type, prior_node_type) do
    node_def = get(node_type)
    defaults = node_def[:contextual_defaults] || %{}
    Map.get(defaults, prior_node_type, %{})
  end
end
