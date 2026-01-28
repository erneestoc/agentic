defmodule Agentic.Integrations.Slack.Adapter do
  @moduledoc """
  Slack Web API adapter for sending messages and parsing events.
  """

  require Logger

  @doc """
  Sends a message to a Slack channel.

  ## Parameters

  - `config` - Map with `bot_token` key
  - `channel` - Channel ID or name (e.g., "#general" or "C1234567890")
  - `text` - Message text (used as fallback for blocks)
  - `opts` - Optional keyword list:
    - `:blocks` - Block Kit JSON for rich formatting
    - `:thread_ts` - Thread timestamp for replying in thread

  ## Returns

  - `{:ok, response}` - On success with message ts and channel
  - `{:error, reason}` - On failure
  """
  def post_message(config, channel, text, opts \\ []) do
    bot_token = config["bot_token"] || config[:bot_token]

    body =
      %{
        channel: channel,
        text: text
      }
      |> maybe_add_blocks(opts[:blocks])
      |> maybe_add_thread_ts(opts[:thread_ts])

    request("/chat.postMessage", bot_token, body)
  end

  @doc """
  Parses a Slack Events API event payload.

  Extracts relevant fields from the event for workflow processing.

  ## Returns

  - `{:ok, %{type: type, channel: channel, user: user, text: text, ts: ts, thread_ts: thread_ts}}`
  - `{:error, :invalid_event}` if event structure is unexpected
  """
  def parse_event(%{"type" => type} = event) do
    {:ok,
     %{
       type: type,
       channel: event["channel"],
       user: event["user"],
       text: event["text"],
       ts: event["ts"],
       thread_ts: event["thread_ts"]
     }}
  end

  def parse_event(_), do: {:error, :invalid_event}

  @doc """
  Verifies Slack request signature for webhook security.

  Uses HMAC-SHA256 with the signing secret to verify the request
  originated from Slack.

  ## Parameters

  - `timestamp` - X-Slack-Request-Timestamp header value
  - `signature` - X-Slack-Signature header value (format: v0=hash)
  - `raw_body` - Raw request body bytes
  - `signing_secret` - Slack app signing secret

  ## Returns

  - `:ok` if signature is valid and timestamp is fresh (within 5 minutes)
  - `:error` if validation fails
  """
  def verify_signature(timestamp, signature, raw_body, signing_secret) do
    with :ok <- verify_timestamp_freshness(timestamp),
         true <- verify_hmac(timestamp, raw_body, signing_secret, signature) do
      :ok
    else
      _ -> :error
    end
  end

  # Private helpers

  defp maybe_add_blocks(body, nil), do: body
  defp maybe_add_blocks(body, blocks) when is_list(blocks), do: Map.put(body, :blocks, blocks)
  defp maybe_add_blocks(body, _), do: body

  defp maybe_add_thread_ts(body, nil), do: body
  defp maybe_add_thread_ts(body, thread_ts), do: Map.put(body, :thread_ts, thread_ts)

  defp verify_timestamp_freshness(timestamp_str) do
    case Integer.parse(timestamp_str || "") do
      {timestamp, ""} ->
        now = System.system_time(:second)
        # Allow 5 minutes of drift for replay protection
        if abs(now - timestamp) <= 300 do
          :ok
        else
          :error
        end

      _ ->
        :error
    end
  end

  defp verify_hmac(timestamp, raw_body, signing_secret, signature) do
    base_string = "v0:#{timestamp}:#{raw_body}"

    expected =
      :crypto.mac(:hmac, :sha256, signing_secret, base_string)
      |> Base.encode16(case: :lower)

    expected_signature = "v0=#{expected}"

    Plug.Crypto.secure_compare(expected_signature, signature)
  end

  defp api_url do
    Application.get_env(:agentic, :slack_api_url, "https://slack.com/api")
  end

  defp request(endpoint, bot_token, body) do
    url = "#{api_url()}#{endpoint}"
    headers = [
      {"content-type", "application/json"},
      {"authorization", "Bearer #{bot_token}"}
    ]

    case Req.post(url, json: body, headers: headers) do
      {:ok, %{status: 200, body: %{"ok" => true} = response}} ->
        {:ok, response}

      {:ok, %{status: 200, body: %{"ok" => false, "error" => error}}} ->
        Logger.error("Slack API error: #{error}")
        {:error, {:slack_error, error}}

      {:ok, %{status: status, body: body}} ->
        Logger.error("Slack API HTTP error: status=#{status} body=#{inspect(body)}")
        {:error, {:api_error, status, body}}

      {:error, reason} ->
        Logger.error("Slack API request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end
end
