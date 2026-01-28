defmodule Agentic.Integrations.SMS.Adapter do
  @moduledoc """
  Twilio SMS API adapter for sending and receiving messages.
  """

  require Logger

  @doc """
  Sends an SMS message via Twilio.

  ## Parameters
    - config: Map with account_sid, auth_token, from_number
    - to: Recipient phone number in E.164 format (+1234567890)
    - body: Message text

  ## Returns
    - {:ok, %{sid: message_sid, status: status}}
    - {:error, reason}
  """
  def send_message(config, to, body) do
    case validate_e164(to) do
      :ok ->
        do_send_message(config, to, body)

      {:error, :invalid_e164} ->
        Logger.error("SMS send failed: invalid phone number format: #{to}")
        {:error, "Invalid phone number format. Must be E.164 (+1234567890)"}
    end
  end

  defp do_send_message(config, to, body) do
    # Configure ex_twilio with credentials from config
    Application.put_env(:ex_twilio, :account_sid, config["account_sid"])
    Application.put_env(:ex_twilio, :auth_token, config["auth_token"])

    from_number = config["from_number"]

    case ExTwilio.Message.create(to: to, from: from_number, body: body) do
      {:ok, message} ->
        Logger.info("SMS sent successfully: sid=#{message.sid}")
        {:ok, %{sid: message.sid, status: message.status}}

      # ExTwilio returns 3-tuple with status code for API errors
      {:error, %{"message" => msg}, _status} ->
        Logger.error("SMS send failed: #{msg}")
        {:error, msg}

      {:error, %{message: msg}} ->
        Logger.error("SMS send failed: #{msg}")
        {:error, msg}

      {:error, reason} ->
        Logger.error("SMS send failed: #{inspect(reason)}")
        {:error, inspect(reason)}
    end
  end

  @doc """
  Validates that a phone number is in E.164 format.

  E.164 format: + followed by 1-15 digits, starting with country code (1-9).
  Examples: +14155551234, +442071234567

  ## Returns
    - :ok if valid
    - {:error, :invalid_e164} if invalid
  """
  def validate_e164(phone) when is_binary(phone) do
    # E.164 format: + followed by 1-15 digits, first digit 1-9
    if Regex.match?(~r/^\+[1-9]\d{1,14}$/, phone) do
      :ok
    else
      {:error, :invalid_e164}
    end
  end

  def validate_e164(_), do: {:error, :invalid_e164}

  @doc """
  Parses an incoming Twilio SMS webhook payload.

  Twilio sends form-urlencoded POST with parameters like:
    - From: sender phone number
    - To: recipient phone number (your Twilio number)
    - Body: message text
    - MessageSid: unique message identifier
    - AccountSid, etc.

  ## Returns
    - {:ok, %{from: from, to: to, body: body, message_sid: sid}}
    - {:error, :invalid_payload}
  """
  def parse_webhook(params) do
    with from when is_binary(from) <- params["From"],
         to when is_binary(to) <- params["To"],
         body when is_binary(body) <- params["Body"],
         message_sid when is_binary(message_sid) <- params["MessageSid"] do
      {:ok,
       %{
         from: from,
         to: to,
         body: body,
         message_sid: message_sid
       }}
    else
      _ -> {:error, :invalid_payload}
    end
  end
end
