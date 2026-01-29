defmodule Agentic.NLBuilder.Tools do
  @moduledoc """
  Tools for the NL Builder AI agent.

  Discovery tools allow the agent to explore available node types, credentials,
  and integrations at runtime rather than hardcoding them in prompts.
  """

  alias Agentic.Workflows.NodeTypes
  alias Agentic.Credentials
  alias Agentic.Accounts.Organization

  @doc """
  Returns tool definitions formatted for LLM function calling.

  These are the discovery tools - manipulation tools will be added in later plans.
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
  Executes a discovery tool and returns the result.

  ## Examples

      iex> execute("list_node_types", %{"category" => "trigger"}, org)
      {:ok, %{category: "trigger", label: "Triggers", ...}}

      iex> execute("list_credentials", %{}, org)
      {:ok, %{credentials: [...]}}

  """
  def execute(tool_name, args, %Organization{} = org) do
    case tool_name do
      "list_node_types" -> list_node_types(args)
      "get_node_type_details" -> get_node_type_details(args)
      "list_credentials" -> list_credentials(args, org)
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
end
