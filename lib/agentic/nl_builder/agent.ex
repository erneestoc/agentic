defmodule Agentic.NLBuilder.Agent do
  @moduledoc """
  AI agent for natural language workflow building.

  Uses a plan-then-execute pattern:
  1. Understand user intent via conversation
  2. Discover available capabilities (node types, credentials)
  3. Create a plan and confirm with user
  4. Execute the plan to build the workflow
  """

  alias Agentic.NLBuilder.Tools
  alias Agentic.Executions.AgentLoop
  alias Agentic.Credentials
  alias Agentic.Accounts.Organization

  require Logger

  @system_prompt """
  You are an AI assistant that helps users create automation workflows through natural language.

  ## Your Capabilities
  You have access to tools to:
  1. **Discover** what's available (node types, credentials)
  2. **Build** workflows (create workflow, add nodes, connect them)
  3. **Verify** the result (get workflow summary)

  ## Your Process
  1. Understand what the user wants to build
  2. Use list_node_types to find appropriate nodes
  3. Use list_credentials to check available integrations
  4. Create the workflow with create_workflow
  5. Add nodes with add_node (triggers first, then processing, then actions)
  6. Connect nodes with connect_nodes
  7. Update any node configurations with update_node_config
  8. Use get_workflow_summary to verify the result
  9. Present the result to the user

  ## Guidelines
  - Start triggers on the left (x: 100), processing in middle (x: 400), actions on right (x: 700)
  - Use vertical spacing of 150 between nodes
  - Pick reasonable defaults for configurations when not specified
  - Mention what you're doing as you build ("Adding a webhook trigger...", "Connecting to the AI prompt node...")
  - If the user's request is unclear, ask a clarifying question
  - After building, summarize what you created and suggest how to test it

  ## Node Categories
  - **Triggers**: Start the workflow (webhook, schedule, email, WhatsApp, Stripe, etc.)
  - **AI**: LLM-powered nodes (ai_prompt, ai_extract, ai_classify, ai_assistant)
  - **Logic**: Control flow (condition, switch, loop, merge)
  - **Transform**: Data manipulation (parse_json, transform_data, extract_text)
  - **Actions**: Output (http_request, send_slack, send_sms, send_whatsapp, create_payment_link)
  """

  @doc """
  Runs the NL Builder agent for a conversation turn.

  Returns {:ok, response, workflow_id} or {:error, reason}
  """
  def run(%Organization{} = org, messages, opts \\ []) do
    # Get the user's configured LLM credential
    credential = get_llm_credential(org, opts)

    unless credential do
      Logger.warning("No LLM credential configured for NL Builder")
      return_no_credential_message()
    else
      run_with_credential(org, credential, messages, opts)
    end
  end

  defp run_with_credential(org, credential, messages, _opts) do
    # Build tool definitions with org context for credential lookup
    tools = build_tools(org)

    # Configure agent
    config = %{
      provider: credential.provider,
      model: get_model_for_provider(credential.provider),
      api_key: get_credential_api_key(credential),
      base_url: get_credential_base_url(credential),
      system_prompt: @system_prompt
    }

    # Track workflow_id as tools create it
    Process.put(:nl_builder_workflow_id, nil)

    # Run the agent loop
    result =
      AgentLoop.run_with_config(config, messages,
        max_iterations: 15,
        tools: tools,
        context: %{organization: org},
        on_iteration: fn iteration, response, _tracker ->
          Logger.debug("NL Builder iteration #{iteration}: #{inspect(response.content)}")
        end
      )

    # Get workflow_id if one was created
    workflow_id = Process.get(:nl_builder_workflow_id)
    Process.delete(:nl_builder_workflow_id)

    case result do
      {:ok, %{response: response, stop_reason: :complete}} ->
        {:ok, response, workflow_id}

      {:ok, %{response: response, stop_reason: :max_iterations}} ->
        {:ok, response || "I ran into a limit while building. Here's what I have so far.",
         workflow_id}

      {:ok, %{error: error}} ->
        {:error, error}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp build_tools(org) do
    # Get tool definitions
    tool_defs = Tools.all_tool_definitions()

    # Build executable tool format for ToolRegistry
    Enum.map(tool_defs, fn tool_def ->
      %{
        name: tool_def.name,
        type: "nl_builder",
        description: tool_def.description,
        schema: %{parameters: tool_def.parameters},
        config: %{organization_id: org.id}
      }
    end)
  end

  @doc """
  Executes an NL Builder tool.
  Called by ToolRegistry when tool type is "nl_builder".
  """
  def execute_tool(tool_name, args, config) do
    org = Agentic.Accounts.get_organization!(config["organization_id"])

    result = Tools.execute(tool_name, args, org)

    # Track workflow_id when created
    case {tool_name, result} do
      {"create_workflow", {:ok, %{workflow_id: wf_id}}} ->
        Process.put(:nl_builder_workflow_id, wf_id)
        result

      _ ->
        result
    end
  end

  # Credential helpers
  defp get_llm_credential(org, opts) do
    case Keyword.get(opts, :credential_id) do
      nil ->
        # Find first LLM credential
        Credentials.list_credentials(org)
        |> Enum.find(fn c -> c.provider in ["openai", "anthropic", "openai_compatible"] end)

      credential_id ->
        Credentials.get_credential!(credential_id)
    end
  end

  defp get_model_for_provider("anthropic"), do: "claude-sonnet-4-20250514"
  defp get_model_for_provider("openai"), do: "gpt-4o"
  defp get_model_for_provider(_), do: "gpt-4o"

  defp get_credential_api_key(credential) do
    case Credentials.get_config(credential) do
      {:ok, config} -> config["api_key"]
      _ -> nil
    end
  end

  defp get_credential_base_url(credential) do
    case Credentials.get_config(credential) do
      {:ok, config} -> config["base_url"]
      _ -> nil
    end
  end

  defp return_no_credential_message do
    {:ok,
     """
     I need an LLM credential to help you build workflows.

     Please go to **Resources > Credentials** and add an OpenAI or Anthropic API key, then come back here.
     """, nil}
  end
end
