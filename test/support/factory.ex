defmodule Agentic.Factory do
  @moduledoc """
  ExMachina factories for test data generation.
  """
  use ExMachina.Ecto, repo: Agentic.Repo

  alias Agentic.Accounts.{Organization, User, OrganizationMembership}
  alias Agentic.Workflows.{Workflow, Node, Edge, Trigger}
  alias Agentic.Agents.Agent
  alias Agentic.Credentials.Credential
  alias Agentic.Conversations.{Conversation, Message}
  alias Agentic.Knowledge.KnowledgeSource
  alias Agentic.Integrations.Integration
  alias Agentic.Executions.{WorkflowExecution, NodeExecution}
  alias Agentic.MCP.ServerConfig

  # Organizations

  def organization_factory do
    %Organization{
      name: sequence(:name, &"Test Organization #{&1}"),
      slug: sequence(:slug, &"test-org-#{&1}"),
      settings: %{}
    }
  end

  # Users

  def user_factory do
    %User{
      email: sequence(:email, &"user#{&1}@example.com"),
      hashed_password: Bcrypt.hash_pwd_salt("password123!"),
      confirmed_at: DateTime.utc_now() |> DateTime.truncate(:second)
    }
  end

  def unconfirmed_user_factory do
    struct!(user_factory(), %{confirmed_at: nil})
  end

  # Organization Memberships

  def organization_membership_factory do
    %OrganizationMembership{
      role: "member",
      organization: build(:organization),
      user: build(:user)
    }
  end

  # Workflows

  def workflow_factory do
    %Workflow{
      name: sequence(:name, &"Test Workflow #{&1}"),
      description: "A test workflow",
      status: "draft",
      version: 1,
      settings: %{},
      organization: build(:organization)
    }
  end

  def active_workflow_factory do
    struct!(workflow_factory(), %{status: "active"})
  end

  # Nodes

  def node_factory do
    %Node{
      name: sequence(:name, &"Node #{&1}"),
      type: "transform_data",
      position_x: 100.0,
      position_y: 100.0,
      config: %{},
      workflow: build(:workflow)
    }
  end

  def trigger_node_factory do
    struct!(node_factory(), %{
      name: "Trigger",
      type: "trigger_webhook",
      config: %{}
    })
  end

  def ai_prompt_node_factory do
    struct!(node_factory(), %{
      name: "AI Prompt",
      type: "ai_prompt",
      config: %{
        "prompt" => "Process this: {{input.message}}",
        "model" => "gpt-4o-mini"
      }
    })
  end

  def http_request_node_factory do
    struct!(node_factory(), %{
      name: "HTTP Request",
      type: "http_request",
      config: %{
        "url" => "https://api.example.com/data",
        "method" => "GET"
      }
    })
  end

  def condition_node_factory do
    struct!(node_factory(), %{
      name: "Condition",
      type: "condition",
      config: %{
        "expression" => "input.value > 10"
      }
    })
  end

  def loop_node_factory do
    struct!(node_factory(), %{
      name: "Loop",
      type: "loop",
      config: %{
        "items_field" => "input.items",
        "item_variable" => "loop.item",
        "index_variable" => "loop.index"
      }
    })
  end

  def merge_node_factory do
    struct!(node_factory(), %{
      name: "Merge",
      type: "merge",
      config: %{}
    })
  end

  def switch_node_factory do
    struct!(node_factory(), %{
      name: "Switch",
      type: "switch",
      config: %{
        "input_field" => "input.category"
      }
    })
  end

  # Edges

  def edge_factory do
    %Edge{
      source_handle: "output",
      target_handle: "input",
      condition: nil,
      label: nil,
      workflow: build(:workflow),
      source_node: build(:node),
      target_node: build(:node)
    }
  end

  def conditional_edge_factory do
    struct!(edge_factory(), %{
      condition: %{
        "type" => "boolean_result",
        "expected" => true
      },
      label: "true"
    })
  end

  # Agents

  def agent_factory do
    %Agent{
      name: sequence(:name, &"Test Agent #{&1}"),
      description: "A test agent",
      model_provider: "openai_compatible",
      model_name: "gpt-4o-mini",
      temperature: 0.7,
      max_tokens: 1000,
      system_prompt: "You are a helpful assistant.",
      settings: %{},
      enabled: true,
      organization: build(:organization)
    }
  end

  def anthropic_agent_factory do
    struct!(agent_factory(), %{
      model_provider: "anthropic",
      model_name: "claude-3-haiku-20240307"
    })
  end

  # Credentials

  def credential_factory do
    org = build(:organization)

    %Credential{
      name: sequence(:name, &"Test Credential #{&1}"),
      provider: "openai",
      config: encrypt_config(%{"api_key" => "sk-test-key-123"}),
      organization: org
    }
  end

  def anthropic_credential_factory do
    org = build(:organization)

    %Credential{
      name: sequence(:name, &"Test Credential #{&1}"),
      provider: "anthropic",
      config: encrypt_config(%{"api_key" => "sk-ant-test-key-123"}),
      organization: org
    }
  end

  # Conversations

  def conversation_factory do
    %Conversation{
      channel: "web",
      external_id: sequence(:external_id, &"ext-#{&1}"),
      status: "active",
      state: %{},
      context: %{},
      last_activity_at: DateTime.utc_now() |> DateTime.truncate(:second),
      organization: build(:organization)
    }
  end

  def completed_conversation_factory do
    struct!(conversation_factory(), %{status: "completed"})
  end

  # Messages

  def message_factory do
    %Message{
      role: "user",
      content: sequence(:content, &"Test message #{&1}"),
      metadata: %{},
      conversation: build(:conversation)
    }
  end

  def assistant_message_factory do
    struct!(message_factory(), %{
      role: "assistant",
      content: "Assistant response",
      metadata: %{model: "test-model", usage: %{}}
    })
  end

  def system_message_factory do
    struct!(message_factory(), %{
      role: "system",
      content: "You are a helpful assistant."
    })
  end

  def tool_message_factory do
    struct!(message_factory(), %{
      role: "tool",
      content: nil,
      tool_results: [%{tool_call_id: "call_123", result: %{status: "success"}}]
    })
  end

  # Knowledge Sources

  def knowledge_source_factory do
    %KnowledgeSource{
      name: sequence(:name, &"Test Document #{&1}"),
      file_name: sequence(:file_name, &"document_#{&1}.pdf"),
      file_type: "pdf",
      file_size: 1024,
      status: "ready",
      chunk_count: 0,
      organization: build(:organization)
    }
  end

  # Knowledge Chunks

  def knowledge_chunk_factory do
    %Agentic.Knowledge.KnowledgeChunk{
      content: sequence(:content, &"Chunk content #{&1}"),
      chunk_index: sequence(:chunk_index, & &1),
      metadata: %{},
      knowledge_source: build(:knowledge_source)
    }
  end

  # Triggers

  def trigger_factory do
    %Trigger{
      type: "webhook",
      config: %{},
      enabled: true,
      webhook_token: sequence(:trigger_token, &"trigger-token-#{&1}"),
      workflow: build(:workflow)
    }
  end

  # Integrations

  def integration_factory do
    %Integration{
      name: sequence(:name, &"Test Integration #{&1}"),
      type: "whatsapp",
      status: "active",
      config: %{},
      webhook_token: sequence(:webhook_token, &"integration-token-#{&1}"),
      organization: build(:organization)
    }
  end

  # Workflow Executions

  def workflow_execution_factory do
    %WorkflowExecution{
      status: "pending",
      trigger_data: %{},
      context: %{},
      result: nil,
      error: nil,
      workflow: build(:workflow),
      organization: build(:organization)
    }
  end

  # Node Executions

  def node_execution_factory do
    %NodeExecution{
      status: "pending",
      input: %{},
      output: nil,
      error: nil,
      node: build(:node),
      execution: build(:workflow_execution)
    }
  end

  # MCP Server Configs

  def mcp_server_config_factory do
    %ServerConfig{
      name: sequence(:name, &"MCP Server #{&1}"),
      transport_type: "stdio",
      config: %{"command" => "npx", "args" => ["@modelcontextprotocol/server-everything"]},
      status: "inactive",
      organization: build(:organization)
    }
  end

  # Helper to encrypt credential config using the same method as Agentic.Credentials
  defp encrypt_config(config) do
    key = get_encryption_key()
    plaintext = Jason.encode!(config)
    iv = :crypto.strong_rand_bytes(16)
    {ciphertext, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, plaintext, "", true)
    iv <> tag <> ciphertext
  end

  defp get_encryption_key do
    Application.get_env(:agentic, :encryption_key, default_key())
  end

  defp default_key do
    :crypto.hash(:sha256, "agentic_development_key_change_in_production")
  end
end
