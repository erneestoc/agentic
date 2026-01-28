defmodule Agentic.Integrations.WhatsApp.Adapter do
  @moduledoc """
  WhatsApp Cloud API adapter for sending and receiving messages.
  """

  require Logger

  @doc """
  Sends a text message to a WhatsApp number.
  """
  def send_text_message(config, to, text) do
    phone_number_id = config["phone_number_id"] || config[:phone_number_id]
    access_token = config["access_token"] || config[:access_token]

    url = "#{base_url()}/#{phone_number_id}/messages"

    body = %{
      messaging_product: "whatsapp",
      recipient_type: "individual",
      to: to,
      type: "text",
      text: %{body: text}
    }

    request(url, access_token, body)
  end

  @doc """
  Sends a template message to a WhatsApp number.
  Required for first contact with users (24-hour messaging window).
  """
  def send_template_message(config, to, template_name, language \\ "en", components \\ []) do
    phone_number_id = config["phone_number_id"] || config[:phone_number_id]
    access_token = config["access_token"] || config[:access_token]

    url = "#{base_url()}/#{phone_number_id}/messages"

    body = %{
      messaging_product: "whatsapp",
      recipient_type: "individual",
      to: to,
      type: "template",
      template: %{
        name: template_name,
        language: %{code: language},
        components: components
      }
    }

    request(url, access_token, body)
  end

  @doc """
  Sends an interactive message with buttons.
  """
  def send_button_message(config, to, body_text, buttons) do
    phone_number_id = config["phone_number_id"] || config[:phone_number_id]
    access_token = config["access_token"] || config[:access_token]

    url = "#{base_url()}/#{phone_number_id}/messages"

    formatted_buttons =
      buttons
      |> Enum.take(3)
      |> Enum.map(fn {id, title} ->
        %{type: "reply", reply: %{id: id, title: String.slice(title, 0, 20)}}
      end)

    body = %{
      messaging_product: "whatsapp",
      recipient_type: "individual",
      to: to,
      type: "interactive",
      interactive: %{
        type: "button",
        body: %{text: body_text},
        action: %{buttons: formatted_buttons}
      }
    }

    request(url, access_token, body)
  end

  @doc """
  Downloads media from WhatsApp.
  """
  def download_media(config, media_id) do
    access_token = config["access_token"] || config[:access_token]

    # First get the media URL
    url = "#{base_url()}/#{media_id}"
    headers = [{"authorization", "Bearer #{access_token}"}]

    with {:ok, %{status: 200, body: %{"url" => media_url}}} <- Req.get(url, headers: headers),
         {:ok, %{status: 200, body: data}} <-
           Req.get(media_url, headers: headers, decode_body: false) do
      {:ok, data}
    else
      {:ok, %{status: status, body: body}} ->
        {:error, {:api_error, status, body}}

      {:error, reason} ->
        {:error, {:request_failed, reason}}
    end
  end

  @doc """
  Marks a message as read.
  """
  def mark_as_read(config, message_id) do
    phone_number_id = config["phone_number_id"] || config[:phone_number_id]
    access_token = config["access_token"] || config[:access_token]

    url = "#{base_url()}/#{phone_number_id}/messages"

    body = %{
      messaging_product: "whatsapp",
      status: "read",
      message_id: message_id
    }

    request(url, access_token, body)
  end

  @doc """
  Verifies a webhook challenge from Meta.
  """
  def verify_webhook(params, verify_token) do
    mode = params["hub.mode"]
    token = params["hub.verify_token"]
    challenge = params["hub.challenge"]

    if mode == "subscribe" && token == verify_token do
      {:ok, challenge}
    else
      {:error, :invalid_token}
    end
  end

  @doc """
  Parses an incoming webhook payload.
  """
  def parse_webhook(payload) do
    with %{"entry" => [entry | _]} <- payload,
         %{"changes" => [change | _]} <- entry,
         %{"value" => value} <- change do
      parse_webhook_value(value)
    else
      _ -> {:error, :invalid_payload}
    end
  end

  defp parse_webhook_value(%{"messages" => [message | _]} = value) do
    contact =
      case value do
        %{"contacts" => [contact | _]} -> contact
        _ -> %{}
      end

    {:ok,
     %{
       type: :message,
       from: message["from"],
       message_id: message["id"],
       timestamp: message["timestamp"],
       message_type: message["type"],
       content: extract_message_content(message),
       contact_name: contact["profile"]["name"]
     }}
  end

  defp parse_webhook_value(%{"statuses" => [status | _]}) do
    {:ok,
     %{
       type: :status,
       message_id: status["id"],
       status: status["status"],
       recipient: status["recipient_id"],
       timestamp: status["timestamp"]
     }}
  end

  defp parse_webhook_value(_) do
    {:error, :unknown_webhook_type}
  end

  defp extract_message_content(%{"type" => "text", "text" => %{"body" => body}}) do
    %{type: :text, text: body}
  end

  defp extract_message_content(%{"type" => "interactive", "interactive" => interactive}) do
    case interactive do
      %{"button_reply" => %{"id" => id, "title" => title}} ->
        %{type: :button_reply, button_id: id, button_title: title}

      %{"list_reply" => %{"id" => id, "title" => title}} ->
        %{type: :list_reply, item_id: id, item_title: title}

      _ ->
        %{type: :interactive, data: interactive}
    end
  end

  defp extract_message_content(%{"type" => "image", "image" => image}) do
    %{
      type: :image,
      media_id: image["id"],
      mime_type: image["mime_type"],
      caption: image["caption"]
    }
  end

  defp extract_message_content(%{"type" => "document", "document" => doc}) do
    %{
      type: :document,
      media_id: doc["id"],
      mime_type: doc["mime_type"],
      filename: doc["filename"]
    }
  end

  defp extract_message_content(%{"type" => "audio", "audio" => audio}) do
    %{type: :audio, media_id: audio["id"], mime_type: audio["mime_type"]}
  end

  defp extract_message_content(%{"type" => type}) do
    %{type: String.to_atom(type)}
  end

  defp base_url do
    Application.get_env(:agentic, :whatsapp_api_url, "https://graph.facebook.com/v18.0")
  end

  defp request(url, access_token, body) do
    headers = [
      {"content-type", "application/json"},
      {"authorization", "Bearer #{access_token}"}
    ]

    case Req.post(url, json: body, headers: headers) do
      {:ok, %{status: 200, body: response}} ->
        {:ok, response}

      {:ok, %{status: status, body: body}} ->
        Logger.error("WhatsApp API error: status=#{status} body=#{inspect(body)}")
        {:error, {:api_error, status, body}}

      {:error, reason} ->
        Logger.error("WhatsApp API request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end
end
