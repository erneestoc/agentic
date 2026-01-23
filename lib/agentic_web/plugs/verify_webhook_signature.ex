defmodule AgenticWeb.Plugs.VerifyWebhookSignature do
  @moduledoc """
  Plug for verifying webhook signatures from various providers.

  Supports multiple authentication mechanisms:
  - Twilio: HMAC-SHA1 signature in X-Twilio-Signature header
  - Slack: HMAC-SHA256 with timestamp in X-Slack-Signature header
  - SendGrid: Token-based authentication
  - Internal: Custom X-Webhook-Secret header

  ## Usage

      # In a pipeline or specific route
      plug AgenticWeb.Plugs.VerifyWebhookSignature, provider: :slack

  The plug reads the raw body from conn.assigns[:raw_body], which must be
  populated by CacheBodyReader before Plug.Parsers.
  """

  import Plug.Conn
  require Logger

  @behaviour Plug

  @impl true
  def init(opts) do
    provider = Keyword.fetch!(opts, :provider)

    unless provider in [:twilio, :slack, :sendgrid, :internal] do
      raise ArgumentError, "provider must be one of :twilio, :slack, :sendgrid, :internal"
    end

    %{provider: provider}
  end

  @impl true
  def call(conn, %{provider: provider}) do
    case verify_signature(conn, provider) do
      :ok ->
        conn

      :error ->
        Logger.warning("Webhook signature verification failed for provider: #{provider}")

        conn
        |> put_resp_content_type("application/json")
        |> send_resp(403, Jason.encode!(%{error: "Invalid webhook signature"}))
        |> halt()
    end
  end

  @doc """
  Verifies webhook signature for the specified provider.

  ## Providers

  - `:twilio` - HMAC-SHA1 over URL and sorted POST params, Base64 encoded
  - `:slack` - HMAC-SHA256 with timestamp for replay protection
  - `:sendgrid` - Token-based authentication via query param or header
  - `:internal` - Shared secret in X-Webhook-Secret header

  ## Examples

      iex> verify_signature(conn, :slack)
      :ok

      iex> verify_signature(conn_with_bad_sig, :slack)
      :error
  """
  def verify_signature(conn, provider)

  # Twilio: HMAC-SHA1 over URL + sorted POST params
  # See: https://www.twilio.com/docs/usage/security#validating-requests
  def verify_signature(conn, :twilio) do
    with {:ok, signature} <- get_header(conn, "x-twilio-signature"),
         {:ok, auth_token} <- get_twilio_auth_token(),
         {:ok, url} <- build_request_url(conn) do
      # Build the data string: URL + sorted POST params
      params = conn.body_params || %{}

      data =
        params
        |> Enum.sort_by(fn {key, _value} -> key end)
        |> Enum.reduce(url, fn {key, value}, acc -> acc <> key <> to_string(value) end)

      expected =
        :crypto.mac(:hmac, :sha, auth_token, data)
        |> Base.encode64()

      if Plug.Crypto.secure_compare(expected, signature) do
        :ok
      else
        :error
      end
    else
      _ -> :error
    end
  end

  # Slack: HMAC-SHA256 with timestamp for replay protection
  # Signature format: v0={hex_digest}, Data format: v0:{timestamp}:{raw_body}
  # See: https://api.slack.com/authentication/verifying-requests-from-slack
  def verify_signature(conn, :slack) do
    with {:ok, signature} <- get_header(conn, "x-slack-signature"),
         {:ok, timestamp} <- get_header(conn, "x-slack-request-timestamp"),
         :ok <- verify_timestamp_freshness(timestamp),
         {:ok, signing_secret} <- get_slack_signing_secret(),
         {:ok, raw_body} <- get_raw_body(conn) do
      base_string = "v0:#{timestamp}:#{raw_body}"

      expected =
        :crypto.mac(:hmac, :sha256, signing_secret, base_string)
        |> Base.encode16(case: :lower)

      expected_signature = "v0=#{expected}"

      if Plug.Crypto.secure_compare(expected_signature, signature) do
        :ok
      else
        :error
      end
    else
      _ -> :error
    end
  end

  # SendGrid: Token-based authentication via query param or header
  # See: https://docs.sendgrid.com/for-developers/tracking-events/getting-started-event-webhook-security-features
  def verify_signature(conn, :sendgrid) do
    expected_token = get_sendgrid_token()

    cond do
      expected_token == nil ->
        # If no token configured, allow (for development)
        :ok

      expected_token == "" ->
        # Empty token means authentication disabled
        :ok

      true ->
        # Check query param or custom header
        provided_token =
          conn.query_params["token"] ||
            get_header_value(conn, "x-sendgrid-token")

        if provided_token && Plug.Crypto.secure_compare(expected_token, provided_token) do
          :ok
        else
          :error
        end
    end
  end

  # Internal: Shared secret in X-Webhook-Secret header
  def verify_signature(conn, :internal) do
    with {:ok, provided_secret} <- get_header(conn, "x-webhook-secret"),
         {:ok, expected_secret} <- get_internal_webhook_secret() do
      if Plug.Crypto.secure_compare(expected_secret, provided_secret) do
        :ok
      else
        :error
      end
    else
      _ -> :error
    end
  end

  # Private helpers

  defp get_header(conn, header_name) do
    case get_req_header(conn, header_name) do
      [value | _] -> {:ok, value}
      [] -> :error
    end
  end

  defp get_header_value(conn, header_name) do
    case get_req_header(conn, header_name) do
      [value | _] -> value
      [] -> nil
    end
  end

  defp get_raw_body(conn) do
    case conn.assigns[:raw_body] do
      nil -> :error
      body -> {:ok, body}
    end
  end

  defp verify_timestamp_freshness(timestamp_str) do
    case Integer.parse(timestamp_str) do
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

  defp build_request_url(conn) do
    scheme = if conn.scheme == :https, do: "https", else: "http"
    host = conn.host
    port = conn.port
    path = conn.request_path

    # Include port only if non-standard
    url =
      case {scheme, port} do
        {"https", 443} -> "#{scheme}://#{host}#{path}"
        {"http", 80} -> "#{scheme}://#{host}#{path}"
        _ -> "#{scheme}://#{host}:#{port}#{path}"
      end

    {:ok, url}
  end

  # Configuration getters

  defp get_twilio_auth_token do
    case Application.get_env(:ex_twilio, :auth_token) do
      nil -> :error
      token -> {:ok, token}
    end
  end

  defp get_slack_signing_secret do
    case Application.get_env(:slack, :signing_secret) do
      nil -> :error
      secret -> {:ok, secret}
    end
  end

  defp get_sendgrid_token do
    Application.get_env(:agentic, :sendgrid_webhook_token)
  end

  defp get_internal_webhook_secret do
    case Application.get_env(:agentic, :webhook_secret) do
      nil -> :error
      secret -> {:ok, secret}
    end
  end
end
