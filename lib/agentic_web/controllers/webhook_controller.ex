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

  defp handle_webhook(conn, %{type: "http"} = integration, params) do
    trigger_data = Map.drop(params, ["token"])

    # Optional signature validation
    case verify_internal_signature(conn, integration) do
      :ok ->
        trigger_http_webhook(integration, trigger_data)

        conn
        |> put_status(:ok)
        |> json(%{status: "accepted", message: "Workflow triggered"})

      :error ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "Invalid webhook signature"})
    end
  end

  defp handle_webhook(conn, _integration, _params) do
    conn
    |> put_status(:ok)
    |> json(%{status: "received"})
  end

  # Verify optional webhook secret for internal HTTP webhooks
  defp verify_internal_signature(conn, integration) do
    webhook_secret = get_in(integration.config, ["webhook_secret"])

    case webhook_secret do
      nil ->
        # No secret configured, allow request through (backward compatible)
        :ok

      secret when is_binary(secret) ->
        # Check X-Webhook-Secret header
        case Plug.Conn.get_req_header(conn, "x-webhook-secret") do
          [provided_secret] ->
            if Plug.Crypto.secure_compare(secret, provided_secret) do
              :ok
            else
              :error
            end

          _ ->
            :error
        end
    end
  end

  # Trigger workflows associated with an HTTP integration
  defp trigger_http_webhook(integration, trigger_data) do
    integration_id = integration.id |> to_string()

    # Find all enabled webhook triggers that reference this integration
    triggers = Workflows.list_triggers_by_integration(integration_id)

    Logger.info(
      "Triggering #{length(triggers)} workflow(s) for HTTP webhook integration #{integration.id}"
    )

    # Trigger each workflow asynchronously
    for trigger <- triggers do
      case Executions.create_execution_from_trigger(trigger, trigger_data) do
        {:ok, execution} ->
          %{execution_id: execution.id}
          |> WorkflowExecutor.new()
          |> Oban.insert()

          Logger.info("Queued execution #{execution.id} for trigger #{trigger.id}")

        {:error, reason} ->
          Logger.error("Failed to create execution for trigger #{trigger.id}: #{inspect(reason)}")
      end
    end

    :ok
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

  @doc """
  Handles Twilio inbound SMS webhook.
  Twilio sends form-urlencoded POST with From, To, Body, MessageSid, etc.
  Returns TwiML response (empty Response = no reply SMS).
  """
  def receive_sms(conn, %{"token" => token} = params) do
    case Integrations.get_integration_by_webhook_token(token) do
      nil ->
        conn
        |> put_status(:not_found)
        |> put_resp_content_type("application/xml")
        |> text(~s(<?xml version="1.0" encoding="UTF-8"?><Response></Response>))

      %{type: "sms"} = integration ->
        case Agentic.Integrations.SMS.Adapter.parse_webhook(params) do
          {:ok, message_data} ->
            trigger_sms_workflows(integration, message_data)

            # Return empty TwiML response (no reply SMS)
            conn
            |> put_resp_content_type("application/xml")
            |> text(~s(<?xml version="1.0" encoding="UTF-8"?><Response></Response>))

          {:error, _reason} ->
            conn
            |> put_resp_content_type("application/xml")
            |> text(~s(<?xml version="1.0" encoding="UTF-8"?><Response></Response>))
        end

      _other ->
        conn
        |> put_status(:bad_request)
        |> put_resp_content_type("application/xml")
        |> text(~s(<?xml version="1.0" encoding="UTF-8"?><Response></Response>))
    end
  end

  # Trigger workflows associated with an SMS integration
  defp trigger_sms_workflows(integration, message_data) do
    integration_id = integration.id |> to_string()

    # Find all enabled SMS triggers that reference this integration
    triggers =
      Workflows.list_triggers_by_integration(integration_id)
      |> Enum.filter(fn trigger -> trigger.type == "sms" end)

    Logger.info("Triggering #{length(triggers)} workflow(s) for SMS from #{message_data.from}")

    # Trigger each workflow asynchronously
    for trigger <- triggers do
      # Pass SMS data as trigger data
      trigger_data = %{
        "from" => message_data.from,
        "to" => message_data.to,
        "body" => message_data.body,
        "message_sid" => message_data.message_sid
      }

      case Executions.create_execution_from_trigger(trigger, trigger_data) do
        {:ok, execution} ->
          %{execution_id: execution.id}
          |> WorkflowExecutor.new()
          |> Oban.insert()

          Logger.info("Queued execution #{execution.id} for SMS trigger #{trigger.id}")

        {:error, reason} ->
          Logger.error(
            "Failed to create execution for SMS trigger #{trigger.id}: #{inspect(reason)}"
          )
      end
    end

    :ok
  end

  @doc """
  Handles SendGrid inbound parse webhook.
  SendGrid sends multipart form data with email content.
  """
  def receive_email(conn, params) do
    # Parse email data from SendGrid format
    email_data = parse_sendgrid_email(params)

    # Route by recipient address
    case extract_workflow_trigger(email_data.to) do
      {:ok, trigger} ->
        if trigger.enabled do
          # Create execution with email as trigger data
          trigger_data = %{
            "from" => email_data.from,
            "to" => email_data.to,
            "subject" => email_data.subject,
            "text" => email_data.text,
            "html" => email_data.html,
            "attachments" => email_data.attachments,
            "headers" => email_data.headers
          }

          {:ok, execution} = Executions.create_execution_from_trigger(trigger, trigger_data)
          WorkflowExecutor.new(%{execution_id: execution.id}) |> Oban.insert()

          text(conn, "OK")
        else
          text(conn, "Trigger disabled")
        end

      :not_found ->
        Logger.info("No workflow trigger found for email to: #{email_data.to}")
        text(conn, "OK")
    end
  end

  defp parse_sendgrid_email(params) do
    # SendGrid inbound parse fields:
    # - from: sender email
    # - to: recipient email(s)
    # - subject: email subject
    # - text: plain text body
    # - html: HTML body
    # - attachments: number of attachments
    # - attachment1, attachment2, etc.: file uploads (if configured)

    attachments = parse_attachments(params)

    %{
      from: params["from"] || "",
      to: params["to"] || "",
      subject: params["subject"] || "",
      text: params["text"] || "",
      html: params["html"] || "",
      headers: params["headers"] || "",
      attachments: attachments
    }
  end

  defp parse_attachments(params) do
    # Get attachment count
    count = String.to_integer(params["attachments"] || "0")

    if count > 0 do
      # Attachments come as attachment1, attachment2, etc.
      # Each is a Plug.Upload struct
      1..count
      |> Enum.map(fn i ->
        case params["attachment#{i}"] do
          %Plug.Upload{filename: filename, content_type: content_type, path: path} ->
            # Read file and base64 encode
            {:ok, content} = File.read(path)

            %{
              "filename" => filename,
              "content_type" => content_type,
              "content" => Base.encode64(content),
              "size" => byte_size(content)
            }

          _ ->
            nil
        end
      end)
      |> Enum.reject(&is_nil/1)
    else
      []
    end
  end

  defp extract_workflow_trigger(to_address) do
    # Parse recipient address to find workflow
    # Format: workflow-{trigger_id}@inbound.domain.com
    # Or stored as trigger config: email_address field

    case Workflows.get_trigger_by_email_address(to_address) do
      nil -> :not_found
      trigger -> {:ok, trigger}
    end
  end

  @doc """
  Handles Slack Events API webhook.
  Handles URL verification challenge and event callbacks.
  """
  def receive_slack(conn, %{"type" => "url_verification", "challenge" => challenge}) do
    # Slack URL verification challenge (no signature check for initial verification)
    json(conn, %{challenge: challenge})
  end

  def receive_slack(conn, %{"type" => "event_callback"} = params) do
    # Verify signature using raw body
    signing_secret = get_slack_signing_secret()
    timestamp = get_req_header(conn, "x-slack-request-timestamp") |> List.first()
    signature = get_req_header(conn, "x-slack-signature") |> List.first()
    raw_body = conn.assigns[:raw_body]

    case Agentic.Integrations.Slack.Adapter.verify_signature(
           timestamp,
           signature,
           raw_body,
           signing_secret
         ) do
      :ok ->
        process_slack_event(params)
        json(conn, %{ok: true})

      :error ->
        conn
        |> put_status(403)
        |> json(%{error: "Invalid signature"})
    end
  end

  def receive_slack(conn, _params) do
    json(conn, %{ok: true})
  end

  defp get_slack_signing_secret do
    Application.get_env(:agentic, :slack, [])[:signing_secret]
  end

  defp process_slack_event(%{"event" => event, "team_id" => team_id}) do
    # Ignore bot messages to prevent loops
    if event["bot_id"] == nil do
      case Integrations.get_slack_integration_by_team(team_id) do
        nil ->
          Logger.debug("No Slack integration found for team #{team_id}")

        integration ->
          event_data = %{
            "channel" => event["channel"],
            "user" => event["user"],
            "text" => event["text"],
            "ts" => event["ts"],
            "thread_ts" => event["thread_ts"],
            "team" => team_id,
            "event_type" => event["type"]
          }

          trigger_slack_workflows(integration, event_data)
      end
    end
  end

  defp process_slack_event(_), do: :ok

  defp trigger_slack_workflows(integration, event_data) do
    integration_id = integration.id |> to_string()

    # Find all enabled Slack triggers that reference this integration
    triggers =
      Workflows.list_triggers_by_integration(integration_id)
      |> Enum.filter(fn trigger -> trigger.type == "slack" end)

    Logger.info(
      "Triggering #{length(triggers)} workflow(s) for Slack event in channel #{event_data["channel"]}"
    )

    # Trigger each workflow asynchronously
    for trigger <- triggers do
      case Executions.create_execution_from_trigger(trigger, event_data) do
        {:ok, execution} ->
          %{execution_id: execution.id}
          |> WorkflowExecutor.new()
          |> Oban.insert()

          Logger.info("Queued execution #{execution.id} for Slack trigger #{trigger.id}")

        {:error, reason} ->
          Logger.error(
            "Failed to create execution for Slack trigger #{trigger.id}: #{inspect(reason)}"
          )
      end
    end

    :ok
  end

  @doc """
  Handles Stripe webhook events.
  Verifies the signature using the credential's webhook secret,
  then dispatches to the WebhookHandler for processing.
  """
  def receive_stripe(conn, %{"credential_id" => credential_id}) do
    raw_body = conn.assigns[:raw_body]

    case Plug.Conn.get_req_header(conn, "stripe-signature") do
      [signature] ->
        try do
          credential = Agentic.Credentials.get_credential!(credential_id)
          {:ok, config} = Agentic.Credentials.get_config(credential)

          webhook_secret = config["test_webhook_secret"] || config["live_webhook_secret"]

          if is_nil(webhook_secret) do
            Logger.warning("No webhook secret configured for Stripe credential #{credential_id}")
            conn |> put_status(400) |> json(%{error: "No webhook secret configured"})
          else
            case Stripe.Webhook.construct_event(raw_body, signature, webhook_secret) do
              {:ok, %Stripe.Event{} = event} ->
                Agentic.Integrations.Stripe.WebhookHandler.handle_event(event, credential)
                json(conn, %{received: true})

              {:error, reason} ->
                Logger.warning(
                  "Stripe webhook verification failed for credential #{credential_id}: #{inspect(reason)}"
                )

                conn |> put_status(400) |> json(%{error: "Invalid signature"})
            end
          end
        rescue
          Ecto.NoResultsError ->
            Logger.warning("Stripe webhook received for unknown credential: #{credential_id}")
            conn |> put_status(404) |> json(%{error: "Credential not found"})
        end

      [] ->
        conn |> put_status(400) |> json(%{error: "Missing Stripe-Signature header"})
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
