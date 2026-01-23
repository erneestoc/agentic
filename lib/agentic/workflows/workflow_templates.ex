defmodule Agentic.Workflows.WorkflowTemplates do
  @moduledoc """
  Pre-built workflow templates organized by category.
  Each template includes name, description, category, and full workflow definition.
  """

  @categories %{
    marketing: %{label: "Marketing", description: "Lead capture, campaigns, social"},
    sales: %{label: "Sales", description: "Lead qualification, follow-ups"},
    support: %{label: "Support", description: "Ticket routing, auto-replies"},
    operations: %{label: "Operations", description: "Data sync, notifications"},
    ai: %{label: "AI Workflows", description: "Content generation, analysis"}
  }

  @templates [
    # MARKETING (3 templates)
    %{
      id: "lead_capture_email",
      name: "Lead Capture to Email",
      description: "Capture leads from webhook and send notification email",
      category: :marketing,
      featured: true,
      nodes: [
        %{
          id: "n1",
          type: "trigger_webhook",
          name: "Lead Webhook",
          position_x: 100,
          position_y: 100,
          config: %{method: "POST"}
        },
        %{
          id: "n2",
          type: "ai_extract",
          name: "Extract Contact",
          position_x: 300,
          position_y: 100,
          config: %{fields: ~s({"name":"string","email":"string","company":"string"})}
        },
        %{
          id: "n3",
          type: "send_email",
          name: "Notify Sales",
          position_x: 500,
          position_y: 100,
          config: %{to: "sales@example.com", subject: "New Lead: {{name}}"}
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3"}
      ]
    },
    %{
      id: "content_generator",
      name: "AI Content Generator",
      description: "Generate marketing content from a brief",
      category: :marketing,
      nodes: [
        %{
          id: "n1",
          type: "trigger_webhook",
          name: "Content Brief",
          position_x: 100,
          position_y: 100,
          config: %{method: "POST"}
        },
        %{
          id: "n2",
          type: "ai_prompt",
          name: "Generate Content",
          position_x: 300,
          position_y: 100,
          config: %{
            prompt: "Write marketing content based on:\n\n{{input}}",
            model: "gpt-4o",
            temperature: 0.8
          }
        },
        %{
          id: "n3",
          type: "respond",
          name: "Return Content",
          position_x: 500,
          position_y: 100,
          config: %{status: 200, body: ~s({"content": "{{response}}"})}
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3"}
      ]
    },
    %{
      id: "social_sentiment",
      name: "Social Media Sentiment",
      description: "Analyze sentiment of social mentions",
      category: :marketing,
      nodes: [
        %{
          id: "n1",
          type: "trigger_webhook",
          name: "Social Mention",
          position_x: 100,
          position_y: 100,
          config: %{}
        },
        %{
          id: "n2",
          type: "ai_classify",
          name: "Sentiment",
          position_x: 300,
          position_y: 100,
          config: %{categories: ["positive", "negative", "neutral"]}
        },
        %{
          id: "n3",
          type: "condition",
          name: "Check Negative",
          position_x: 500,
          position_y: 100,
          config: %{field: "category", operator: "==", value: "negative"}
        },
        %{
          id: "n4",
          type: "send_email",
          name: "Alert Team",
          position_x: 700,
          position_y: 50,
          config: %{subject: "Negative mention alert"}
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3"},
        %{source_node_id: "n3", target_node_id: "n4", source_handle: "true"}
      ]
    },

    # SALES (2 templates)
    %{
      id: "lead_qualifier",
      name: "AI Lead Qualifier",
      description: "Score and route leads based on AI analysis",
      category: :sales,
      featured: true,
      nodes: [
        %{
          id: "n1",
          type: "trigger_webhook",
          name: "New Lead",
          position_x: 100,
          position_y: 100,
          config: %{}
        },
        %{
          id: "n2",
          type: "ai_classify",
          name: "Score Lead",
          position_x: 300,
          position_y: 100,
          config: %{
            categories: ["hot", "warm", "cold"],
            instructions: "Score this lead based on company size and engagement"
          }
        },
        %{
          id: "n3",
          type: "switch",
          name: "Route by Score",
          position_x: 500,
          position_y: 100,
          config: %{
            field: "category",
            cases: %{"hot" => "sales_team", "warm" => "nurture", "cold" => "archive"}
          }
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3"}
      ]
    },
    %{
      id: "follow_up_reminder",
      name: "Follow-up Reminder",
      description: "Send reminder after deal inactivity",
      category: :sales,
      nodes: [
        %{
          id: "n1",
          type: "trigger_schedule",
          name: "Daily Check",
          position_x: 100,
          position_y: 100,
          config: %{schedule_type: "Every day"}
        },
        %{
          id: "n2",
          type: "http_request",
          name: "Get Stale Deals",
          position_x: 300,
          position_y: 100,
          config: %{method: "GET", url: "https://crm.example.com/api/stale-deals"}
        },
        %{
          id: "n3",
          type: "loop",
          name: "Each Deal",
          position_x: 500,
          position_y: 100,
          config: %{items_path: "deals"}
        },
        %{
          id: "n4",
          type: "send_email",
          name: "Send Reminder",
          position_x: 700,
          position_y: 100,
          config: %{subject: "Follow up on {{deal_name}}"}
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3"},
        %{source_node_id: "n3", target_node_id: "n4", source_handle: "item"}
      ]
    },

    # SUPPORT (2 templates)
    %{
      id: "ticket_router",
      name: "Support Ticket Router",
      description: "Auto-route support tickets by topic",
      category: :support,
      featured: true,
      nodes: [
        %{
          id: "n1",
          type: "trigger_email",
          name: "Support Email",
          position_x: 100,
          position_y: 100,
          config: %{}
        },
        %{
          id: "n2",
          type: "ai_classify",
          name: "Classify Issue",
          position_x: 300,
          position_y: 100,
          config: %{categories: ["billing", "technical", "general", "urgent"]}
        },
        %{
          id: "n3",
          type: "switch",
          name: "Route Ticket",
          position_x: 500,
          position_y: 100,
          config: %{
            field: "category",
            cases: %{
              "billing" => "billing_team",
              "technical" => "tech_team",
              "urgent" => "escalation"
            }
          }
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3"}
      ]
    },
    %{
      id: "auto_reply",
      name: "AI Auto-Reply",
      description: "Generate helpful auto-replies to common questions",
      category: :support,
      nodes: [
        %{
          id: "n1",
          type: "trigger_email",
          name: "Customer Email",
          position_x: 100,
          position_y: 100,
          config: %{}
        },
        %{
          id: "n2",
          type: "ai_prompt",
          name: "Generate Reply",
          position_x: 300,
          position_y: 100,
          config: %{
            prompt: "Write a helpful reply to this customer question:\n\n{{body}}",
            model: "gpt-4o-mini"
          }
        },
        %{
          id: "n3",
          type: "send_email",
          name: "Send Reply",
          position_x: 500,
          position_y: 100,
          config: %{to: "{{from}}", subject: "Re: {{subject}}"}
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3"}
      ]
    },

    # OPERATIONS (2 templates)
    %{
      id: "data_sync",
      name: "Data Sync Webhook",
      description: "Sync data between services via webhook",
      category: :operations,
      nodes: [
        %{
          id: "n1",
          type: "trigger_webhook",
          name: "Source Update",
          position_x: 100,
          position_y: 100,
          config: %{method: "POST"}
        },
        %{
          id: "n2",
          type: "transform_data",
          name: "Map Fields",
          position_x: 300,
          position_y: 100,
          config: %{mapping: %{"id" => "source_id", "name" => "display_name"}}
        },
        %{
          id: "n3",
          type: "http_request",
          name: "Update Target",
          position_x: 500,
          position_y: 100,
          config: %{method: "PUT", url: "https://target.example.com/api/sync"}
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3"}
      ]
    },
    %{
      id: "error_alert",
      name: "Error Alert Pipeline",
      description: "Monitor for errors and send alerts",
      category: :operations,
      nodes: [
        %{
          id: "n1",
          type: "trigger_webhook",
          name: "Error Event",
          position_x: 100,
          position_y: 100,
          config: %{}
        },
        %{
          id: "n2",
          type: "condition",
          name: "Is Critical",
          position_x: 300,
          position_y: 100,
          config: %{field: "severity", operator: "==", value: "critical"}
        },
        %{
          id: "n3",
          type: "send_email",
          name: "Alert Team",
          position_x: 500,
          position_y: 50,
          config: %{subject: "CRITICAL: {{error_type}}"}
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3", source_handle: "true"}
      ]
    },

    # AI WORKFLOWS (2 templates)
    %{
      id: "document_processor",
      name: "Document Processor",
      description: "Extract and analyze document content",
      category: :ai,
      featured: true,
      nodes: [
        %{
          id: "n1",
          type: "trigger_webhook",
          name: "Document Upload",
          position_x: 100,
          position_y: 100,
          config: %{}
        },
        %{
          id: "n2",
          type: "extract_text",
          name: "Extract Text",
          position_x: 300,
          position_y: 100,
          config: %{output_mode: "plain_text"}
        },
        %{
          id: "n3",
          type: "ai_extract",
          name: "Extract Data",
          position_x: 500,
          position_y: 100,
          config: %{fields: ~s({"title":"string","date":"string","amount":"number"})}
        },
        %{
          id: "n4",
          type: "respond",
          name: "Return Data",
          position_x: 700,
          position_y: 100,
          config: %{}
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n2", target_node_id: "n3"},
        %{source_node_id: "n3", target_node_id: "n4"}
      ]
    },
    %{
      id: "multi_model_analysis",
      name: "Multi-Model Analysis",
      description: "Analyze with multiple AI models and merge results",
      category: :ai,
      nodes: [
        %{
          id: "n1",
          type: "trigger_webhook",
          name: "Input Data",
          position_x: 100,
          position_y: 150,
          config: %{}
        },
        %{
          id: "n2",
          type: "ai_prompt",
          name: "GPT Analysis",
          position_x: 300,
          position_y: 50,
          config: %{model: "gpt-4o", prompt: "Analyze:\n{{input}}"}
        },
        %{
          id: "n3",
          type: "ai_prompt",
          name: "Claude Analysis",
          position_x: 300,
          position_y: 250,
          config: %{model: "claude-3-sonnet", prompt: "Analyze:\n{{input}}"}
        },
        %{
          id: "n4",
          type: "merge",
          name: "Combine Results",
          position_x: 500,
          position_y: 150,
          config: %{}
        },
        %{
          id: "n5",
          type: "respond",
          name: "Return Combined",
          position_x: 700,
          position_y: 150,
          config: %{}
        }
      ],
      edges: [
        %{source_node_id: "n1", target_node_id: "n2"},
        %{source_node_id: "n1", target_node_id: "n3"},
        %{source_node_id: "n2", target_node_id: "n4", target_handle: "input_a"},
        %{source_node_id: "n3", target_node_id: "n4", target_handle: "input_b"},
        %{source_node_id: "n4", target_node_id: "n5"}
      ]
    }
  ]

  @doc """
  Returns all template categories with their labels and descriptions.
  """
  def categories, do: @categories

  @doc """
  Returns all available workflow templates.
  """
  def all, do: @templates

  @doc """
  Returns only featured templates (marked with `featured: true`).
  """
  def featured, do: Enum.filter(@templates, & &1[:featured])

  @doc """
  Returns templates filtered by category.
  """
  def by_category(category) do
    Enum.filter(@templates, &(&1.category == category))
  end

  @doc """
  Gets a single template by its ID.
  Returns nil if not found.
  """
  def get(id) do
    Enum.find(@templates, &(&1.id == id))
  end
end
