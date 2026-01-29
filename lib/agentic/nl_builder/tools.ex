defmodule Agentic.NLBuilder.Tools do
  @moduledoc """
  Tools for the NL Builder AI agent.

  Discovery tools allow the agent to explore available node types, credentials,
  and integrations at runtime rather than hardcoding them in prompts.
  """

  alias Agentic.Workflows
  alias Agentic.Workflows.NodeTypes
  alias Agentic.Credentials
  alias Agentic.Accounts.Organization
  alias Agentic.Repo

  @doc """
  Returns tool definitions formatted for LLM function calling.

  These are the discovery tools for exploring available node types and credentials.
  """
  def discovery_tool_definitions do
    [
      %{
        name: "list_node_types",
        description: """
        Lists all available workflow node types organized by category.
        Use this to discover what actions, triggers, and logic nodes are available.
        Returns categories (trigger, ai, logic, transform, action) with their node types.
        """,
        parameters: %{
          type: "object",
          properties: %{
            category: %{
              type: "string",
              enum: ["trigger", "ai", "logic", "transform", "action", "all"],
              description: "Filter by category, or 'all' for everything"
            }
          },
          required: []
        }
      },
      %{
        name: "get_node_type_details",
        description: """
        Gets detailed information about a specific node type including its config schema,
        inputs, outputs, and description. Use this when you need to know how to configure
        a specific node.
        """,
        parameters: %{
          type: "object",
          properties: %{
            node_type: %{
              type: "string",
              description:
                "The node type identifier (e.g., 'trigger_webhook', 'ai_prompt', 'http_request')"
            }
          },
          required: ["node_type"]
        }
      },
      %{
        name: "list_credentials",
        description: """
        Lists available credentials the user has configured.
        Returns credential names, types, and IDs (never the actual secrets).
        Use this to know which integrations are available.
        """,
        parameters: %{
          type: "object",
          properties: %{
            type: %{
              type: "string",
              description:
                "Filter by credential type (e.g., 'openai', 'anthropic', 'slack', 'twilio')"
            }
          },
          required: []
        }
      }
    ]
  end

  @doc """
  Returns manipulation tool definitions for workflow building.

  These tools allow the AI agent to programmatically construct workflows:
  creating workflows, adding nodes, connecting them, and configuring settings.
  """
  def manipulation_tool_definitions do
    [
      %{
        name: "create_workflow",
        description: """
        Creates a new workflow with the given name and description.
        Returns the workflow ID which is needed for adding nodes.
        Call this first before adding nodes.
        """,
        parameters: %{
          type: "object",
          properties: %{
            name: %{
              type: "string",
              description: "Name for the workflow (e.g., 'Email Summarizer', 'Slack Notifier')"
            },
            description: %{
              type: "string",
              description: "Brief description of what the workflow does"
            }
          },
          required: ["name"]
        }
      },
      %{
        name: "add_node",
        description: """
        Adds a node to the workflow. Returns the node ID for connecting.

        Position nodes logically:
        - Triggers on the left (x: 100)
        - Processing in the middle (x: 400)
        - Actions on the right (x: 700)
        - Vertical spacing of ~150 between nodes
        """,
        parameters: %{
          type: "object",
          properties: %{
            workflow_id: %{
              type: "string",
              description: "The workflow ID from create_workflow"
            },
            node_type: %{
              type: "string",
              description:
                "The node type (e.g., 'trigger_webhook', 'ai_prompt', 'http_request')"
            },
            name: %{
              type: "string",
              description: "Display name for the node"
            },
            config: %{
              type: "object",
              description: "Node configuration matching the config_schema for this node type"
            },
            position_x: %{
              type: "number",
              description: "X position (default: auto-layout)"
            },
            position_y: %{
              type: "number",
              description: "Y position (default: auto-layout)"
            }
          },
          required: ["workflow_id", "node_type"]
        }
      },
      %{
        name: "connect_nodes",
        description: """
        Creates an edge connecting two nodes. Data flows from source to target.
        """,
        parameters: %{
          type: "object",
          properties: %{
            workflow_id: %{
              type: "string",
              description: "The workflow ID"
            },
            source_node_id: %{
              type: "string",
              description: "ID of the node to connect FROM"
            },
            target_node_id: %{
              type: "string",
              description: "ID of the node to connect TO"
            },
            source_handle: %{
              type: "string",
              description: "Output handle on source node (optional, for conditional outputs)"
            }
          },
          required: ["workflow_id", "source_node_id", "target_node_id"]
        }
      },
      %{
        name: "update_node_config",
        description: """
        Updates the configuration of an existing node.
        Use this to set required config fields after adding a node.
        """,
        parameters: %{
          type: "object",
          properties: %{
            node_id: %{
              type: "string",
              description: "The node ID to update"
            },
            config: %{
              type: "object",
              description: "Configuration fields to update (merged with existing config)"
            }
          },
          required: ["node_id", "config"]
        }
      },
      %{
        name: "get_workflow_summary",
        description: """
        Gets a summary of the current workflow structure including all nodes and connections.
        Use this to verify the workflow looks correct before finishing.
        """,
        parameters: %{
          type: "object",
          properties: %{
            workflow_id: %{
              type: "string",
              description: "The workflow ID"
            }
          },
          required: ["workflow_id"]
        }
      }
    ]
  end

  @doc """
  Returns all tool definitions (discovery + manipulation).
  """
  def all_tool_definitions do
    discovery_tool_definitions() ++ manipulation_tool_definitions()
  end

  @doc """
  Executes a tool and returns the result.

  Supports both discovery tools (list_node_types, get_node_type_details, list_credentials)
  and manipulation tools (create_workflow, add_node, connect_nodes, update_node_config, get_workflow_summary).

  ## Examples

      iex> execute("list_node_types", %{"category" => "trigger"}, org)
      {:ok, %{category: "trigger", label: "Triggers", ...}}

      iex> execute("create_workflow", %{"name" => "My Workflow"}, org)
      {:ok, %{workflow_id: "...", name: "My Workflow", message: "..."}}

  """
  def execute(tool_name, args, %Organization{} = org) do
    case tool_name do
      # Discovery tools
      "list_node_types" -> list_node_types(args)
      "get_node_type_details" -> get_node_type_details(args)
      "list_credentials" -> list_credentials(args, org)
      # Manipulation tools
      "create_workflow" -> create_workflow(args, org)
      "add_node" -> add_node(args)
      "connect_nodes" -> connect_nodes(args)
      "update_node_config" -> update_node_config(args)
      "get_workflow_summary" -> get_workflow_summary(args)
      _ -> {:error, "Unknown tool: #{tool_name}"}
    end
  end

  @doc """
  Lists node types, optionally filtered by category.

  ## Examples

      iex> list_node_types(%{"category" => "trigger"})
      {:ok, %{category: "trigger", label: "Triggers", node_types: [...]}}

      iex> list_node_types(%{})
      {:ok, %{categories: [...]}}

  """
  def list_node_types(%{"category" => "all"}), do: list_node_types(%{})

  def list_node_types(%{"category" => category}) when is_binary(category) do
    category_atom =
      try do
        String.to_existing_atom(category)
      rescue
        ArgumentError -> nil
      end

    case NodeTypes.categories()[category_atom] do
      nil ->
        {:error, "Invalid category: #{category}"}

      category_info ->
        types = NodeTypes.for_category(category_atom)

        {:ok,
         %{
           category: category,
           label: category_info.label,
           description: category_info.description,
           node_types: format_node_types(types)
         }}
    end
  end

  def list_node_types(_args) do
    # Return all categories with their node types
    categories =
      NodeTypes.category_order()
      |> Enum.map(fn cat ->
        category_info = NodeTypes.categories()[cat]
        types = NodeTypes.for_category(cat)

        %{
          category: to_string(cat),
          label: category_info.label,
          description: category_info.description,
          node_types: format_node_types(types)
        }
      end)

    {:ok, %{categories: categories}}
  end

  defp format_node_types(types) do
    Enum.map(types, fn {type_id, type_info} ->
      %{
        id: type_id,
        label: type_info.label,
        description: type_info.description,
        inputs: type_info[:inputs] || [],
        outputs: type_info[:outputs] || []
      }
    end)
  end

  @doc """
  Gets detailed information about a specific node type.

  ## Examples

      iex> get_node_type_details(%{"node_type" => "trigger_webhook"})
      {:ok, %{id: "trigger_webhook", label: "Webhook", config_schema: [...]}}

  """
  def get_node_type_details(%{"node_type" => node_type}) do
    case NodeTypes.get(node_type) do
      nil ->
        {:error, "Unknown node type: #{node_type}"}

      type_info ->
        {:ok,
         %{
           id: node_type,
           label: type_info.label,
           description: type_info.description,
           category: to_string(type_info.category),
           inputs: type_info[:inputs] || [],
           outputs: type_info[:outputs] || [],
           config_schema: format_config_schema(type_info[:config_schema] || %{}),
           defaults: type_info[:defaults] || %{}
         }}
    end
  end

  def get_node_type_details(_), do: {:error, "node_type parameter required"}

  defp format_config_schema(schema) do
    Enum.map(schema, fn {field, config} ->
      %{
        field: to_string(field),
        type: to_string(config.type),
        label: config[:label] || to_string(field),
        description: config[:description],
        default: config[:default],
        options: format_options(config[:options]),
        required: config[:required] || false
      }
    end)
  end

  defp format_options(nil), do: nil

  defp format_options(options) when is_list(options) do
    Enum.map(options, fn
      {label, value} -> %{label: label, value: value}
      option -> option
    end)
  end

  defp format_options(options), do: options

  @doc """
  Lists credentials for an organization.

  Never exposes actual secrets - only metadata.

  ## Examples

      iex> list_credentials(%{}, org)
      {:ok, %{credentials: [%{id: "...", name: "My OpenAI", type: "openai"}]}}

      iex> list_credentials(%{"type" => "openai"}, org)
      {:ok, %{credentials: [...], type_filter: "openai"}}

  """
  def list_credentials(%{"type" => type}, %Organization{} = org) when is_binary(type) do
    credentials =
      Credentials.list_credentials(org)
      |> Enum.filter(fn cred -> cred.provider == type end)
      |> format_credentials()

    {:ok, %{credentials: credentials, type_filter: type}}
  end

  def list_credentials(_args, %Organization{} = org) do
    credentials =
      Credentials.list_credentials(org)
      |> format_credentials()

    {:ok, %{credentials: credentials}}
  end

  defp format_credentials(credentials) do
    Enum.map(credentials, fn cred ->
      %{
        id: cred.id,
        name: cred.name,
        type: cred.provider,
        # Never expose actual credentials, just metadata
        description: credential_type_description(cred.provider)
      }
    end)
  end

  defp credential_type_description("openai"), do: "OpenAI API for GPT models"
  defp credential_type_description("anthropic"), do: "Anthropic API for Claude models"
  defp credential_type_description("slack"), do: "Slack integration for messaging"
  defp credential_type_description("twilio"), do: "Twilio for SMS messaging"
  defp credential_type_description("stripe"), do: "Stripe for payments"
  defp credential_type_description("whatsapp"), do: "WhatsApp Business API for messaging"
  defp credential_type_description("smtp"), do: "SMTP for email delivery"
  defp credential_type_description(type), do: "#{type} integration"

  # ============================================
  # Workflow Manipulation Tool Implementations
  # ============================================

  defp create_workflow(%{"name" => name} = args, %Organization{} = org) do
    attrs = %{
      name: name,
      description: args["description"] || "",
      status: "draft"
    }

    case Workflows.create_workflow(org, attrs) do
      {:ok, workflow} ->
        {:ok,
         %{
           workflow_id: workflow.id,
           name: workflow.name,
           message: "Workflow created. Now add nodes with add_node tool."
         }}

      {:error, changeset} ->
        {:error, format_changeset_errors(changeset)}
    end
  end

  defp create_workflow(_args, _org), do: {:error, "name parameter is required"}

  defp add_node(%{"workflow_id" => workflow_id, "node_type" => node_type} = args) do
    workflow = Workflows.get_workflow!(workflow_id)

    # Get default config from node type
    default_config = NodeTypes.default_config(node_type)
    default_name = NodeTypes.default_name(node_type)

    # Merge provided config with defaults
    config = Map.merge(default_config, stringify_keys(args["config"] || %{}))

    # Auto-layout if position not provided
    {pos_x, pos_y} = calculate_position(workflow, node_type, args)

    attrs = %{
      type: node_type,
      name: args["name"] || default_name,
      config: config,
      position_x: pos_x,
      position_y: pos_y
    }

    case Workflows.create_node(workflow, attrs) do
      {:ok, node} ->
        {:ok,
         %{
           node_id: node.id,
           type: node.type,
           name: node.name,
           position: %{x: node.position_x, y: node.position_y}
         }}

      {:error, changeset} ->
        {:error, format_changeset_errors(changeset)}
    end
  rescue
    Ecto.NoResultsError -> {:error, "Workflow not found: #{workflow_id}"}
  end

  defp add_node(_args), do: {:error, "workflow_id and node_type parameters are required"}

  defp calculate_position(workflow, node_type, args) do
    if args["position_x"] && args["position_y"] do
      {args["position_x"], args["position_y"]}
    else
      # Auto-layout based on node type and existing nodes
      workflow = Repo.preload(workflow, :nodes)
      existing_count = length(workflow.nodes)

      x =
        case NodeTypes.get(node_type)[:category] do
          :trigger -> 100
          :ai -> 400
          :logic -> 400
          :transform -> 400
          :action -> 700
          _ -> 400
        end

      # Stack vertically with 150px spacing
      y = 100 + existing_count * 150

      {x, y}
    end
  end

  defp connect_nodes(
         %{
           "workflow_id" => workflow_id,
           "source_node_id" => source_id,
           "target_node_id" => target_id
         } = args
       ) do
    workflow = Workflows.get_workflow!(workflow_id)

    attrs = %{
      source_node_id: source_id,
      target_node_id: target_id,
      source_handle: args["source_handle"]
    }

    case Workflows.create_edge(workflow, attrs) do
      {:ok, edge} ->
        {:ok,
         %{
           edge_id: edge.id,
           source: edge.source_node_id,
           target: edge.target_node_id,
           message: "Nodes connected successfully"
         }}

      {:error, changeset} ->
        {:error, format_changeset_errors(changeset)}
    end
  rescue
    Ecto.NoResultsError -> {:error, "Workflow not found: #{workflow_id}"}
  end

  defp connect_nodes(_args),
    do: {:error, "workflow_id, source_node_id, and target_node_id are required"}

  defp update_node_config(%{"node_id" => node_id, "config" => new_config}) do
    node = Workflows.get_node!(node_id)

    # Merge new config with existing
    merged_config = Map.merge(node.config || %{}, stringify_keys(new_config))

    case Workflows.update_node(node, %{config: merged_config}) do
      {:ok, updated_node} ->
        {:ok,
         %{
           node_id: updated_node.id,
           config: updated_node.config,
           message: "Node configuration updated"
         }}

      {:error, changeset} ->
        {:error, format_changeset_errors(changeset)}
    end
  rescue
    Ecto.NoResultsError -> {:error, "Node not found: #{node_id}"}
  end

  defp update_node_config(_args), do: {:error, "node_id and config parameters are required"}

  defp get_workflow_summary(%{"workflow_id" => workflow_id}) do
    workflow = Workflows.get_workflow_with_graph!(workflow_id)

    nodes =
      Enum.map(workflow.nodes, fn node ->
        %{
          id: node.id,
          type: node.type,
          name: node.name,
          config: node.config,
          position: %{x: node.position_x, y: node.position_y}
        }
      end)

    edges =
      Enum.map(workflow.edges, fn edge ->
        %{
          source: edge.source_node_id,
          target: edge.target_node_id,
          source_handle: edge.source_handle
        }
      end)

    {:ok,
     %{
       workflow_id: workflow.id,
       name: workflow.name,
       description: workflow.description,
       node_count: length(nodes),
       edge_count: length(edges),
       nodes: nodes,
       edges: edges
     }}
  rescue
    Ecto.NoResultsError -> {:error, "Workflow not found: #{workflow_id}"}
  end

  defp get_workflow_summary(_args), do: {:error, "workflow_id parameter is required"}

  # Helper functions

  defp format_changeset_errors(%Ecto.Changeset{} = changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
    |> Enum.map(fn {field, errors} -> "#{field}: #{Enum.join(errors, ", ")}" end)
    |> Enum.join("; ")
  end

  defp stringify_keys(map) when is_map(map) do
    Map.new(map, fn
      {k, v} when is_atom(k) -> {Atom.to_string(k), stringify_keys(v)}
      {k, v} -> {k, stringify_keys(v)}
    end)
  end

  defp stringify_keys(value), do: value
end
