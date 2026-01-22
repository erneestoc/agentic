defmodule AgenticWeb.WebhookController do
  use AgenticWeb, :controller

  alias Agentic.Integrations
  alias Agentic.Integrations.WhatsApp.Adapter, as: WhatsAppAdapter
  alias Agentic.Workflows
  alias Agentic.Executions
  alias Agentic.Workers.WorkflowExecutor

  require Logger

  @doc """
  Handles webhook verification (used by WhatsApp).
  """
  def verify(conn, %{"token" => token} = params) do
    case Integrations.get_integration_by_webhook_token(token) do
      nil ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Integration not found"})

      integration ->
        verify_webhook(conn, integration, params)
    end
  end

  defp verify_webhook(conn, %{type: "whatsapp"} = integration, params) do
    verify_token = get_in(integration.config, ["verify_token"]) || integration.webhook_token

    case WhatsAppAdapter.verify_webhook(params, verify_token) do
      {:ok, challenge} ->
        text(conn, challenge)

      {:error, :invalid_token} ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "Invalid verification token"})
    end
  end

  defp verify_webhook(conn, _integration, _params) do
    conn
    |> put_status(:ok)
    |> json(%{status: "ok"})
  end

  @doc """
  Handles incoming webhook events.
  """
  def receive(conn, %{"token" => token} = params) do
    case Integrations.get_integration_by_webhook_token(token) do
      nil ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Integration not found"})

      integration ->
        handle_webhook(conn, integration, params)
    end
  end

  defp handle_webhook(conn, %{type: "whatsapp"} = integration, params) do
    case WhatsAppAdapter.parse_webhook(params) do
      {:ok, %{type: :message} = message_data} ->
        process_whatsapp_message(integration, message_data)

        conn
        |> put_status(:ok)
        |> json(%{status: "received"})

      {:ok, %{type: :status}} ->
        # Status updates are acknowledged but not processed
        conn
        |> put_status(:ok)
        |> json(%{status: "received"})

      {:error, reason} ->
        Logger.warning("Failed to parse WhatsApp webhook: #{inspect(reason)}")

        conn
        |> put_status(:ok)
        |> json(%{status: "received"})
    end
  end

  defp handle_webhook(conn, %{type: "http"} = _integration, params) do
    # Generic HTTP webhook - trigger associated workflows
    trigger_data = Map.drop(params, ["token"])

    # Find and trigger workflows (implementation depends on trigger configuration)
    conn
    |> put_status(:ok)
    |> json(%{status: "received", data: trigger_data})
  end

  defp handle_webhook(conn, _integration, _params) do
    conn
    |> put_status(:ok)
    |> json(%{status: "received"})
  end

  @doc """
  Handles workflow trigger webhooks.
  """
  def trigger_workflow(conn, %{"token" => token} = params) do
    case Workflows.get_trigger_by_webhook_token(token) do
      nil ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Trigger not found"})

      trigger ->
        if trigger.enabled do
          trigger_data = Map.drop(params, ["token"])

          case Executions.create_execution_from_trigger(trigger, trigger_data) do
            {:ok, execution} ->
              # Queue the execution
              %{execution_id: execution.id}
              |> WorkflowExecutor.new()
              |> Oban.insert()

              conn
              |> put_status(:accepted)
              |> json(%{
                status: "queued",
                execution_id: execution.id
              })

            {:error, reason} ->
              Logger.error("Failed to create execution: #{inspect(reason)}")

              conn
              |> put_status(:internal_server_error)
              |> json(%{error: "Failed to create execution"})
          end
        else
          conn
          |> put_status(:forbidden)
          |> json(%{error: "Trigger is disabled"})
        end
    end
  end

  # Process incoming WhatsApp message
  defp process_whatsapp_message(integration, message_data) do
    Logger.info("Processing WhatsApp message from #{message_data.from}")

    # Find or create conversation
    org = Agentic.Accounts.get_organization!(integration.organization_id)

    {:ok, conversation} =
      Agentic.Conversations.find_or_create_conversation(
        org,
        "whatsapp",
        message_data.from,
        %{
          external_metadata: %{
            contact_name: message_data.contact_name,
            message_id: message_data.message_id
          }
        }
      )

    # Add user message
    content =
      case message_data.content do
        %{type: :text, text: text} -> text
        %{type: :button_reply, button_title: title} -> title
        %{type: :list_reply, item_title: title} -> title
        _ -> "[#{message_data.message_type} message]"
      end

    {:ok, _message} =
      Agentic.Conversations.create_message(conversation, %{
        role: "user",
        content: content,
        metadata: %{
          whatsapp_message_id: message_data.message_id,
          message_type: message_data.message_type
        }
      })

    # Mark as read in WhatsApp
    whatsapp_config = Integrations.get_whatsapp_config(integration)
    WhatsAppAdapter.mark_as_read(whatsapp_config, message_data.message_id)

    # If conversation has an agent, start conversation server for processing
    if conversation.agent_id do
      case Agentic.Conversations.start_conversation_server(conversation) do
        {:ok, _pid} ->
          Agentic.Conversations.ConversationServer.send_message(
            conversation.id,
            content,
            %{whatsapp_message_id: message_data.message_id}
          )

        {:error, reason} ->
          Logger.error("Failed to start conversation server: #{inspect(reason)}")
      end
    end

    :ok
  end
end
