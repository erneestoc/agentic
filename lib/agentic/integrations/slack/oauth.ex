defmodule Agentic.Integrations.Slack.OAuth do
  @moduledoc """
  Handles Slack OAuth token exchange for app installation.

  Implements the OAuth 2.0 flow for Slack app installation:
  1. Generate authorization URL with scopes and state
  2. Exchange authorization code for tokens
  """

  require Logger

  @authorize_url "https://slack.com/oauth/v2/authorize"
  @token_url "https://slack.com/api/oauth.v2.access"

  @doc """
  Generates the Slack OAuth authorization URL.

  ## Parameters

  - `integration_id` - Integration ID to encode in state for CSRF protection
  - `redirect_uri` - Callback URL for OAuth redirect

  ## Returns

  Authorization URL string to redirect users to.
  """
  def authorize_url(integration_id, redirect_uri) do
    config = slack_config()
    client_id = config[:client_id]

    scopes =
      "chat:write,channels:history,channels:read,app_mentions:read,im:history,groups:read,groups:history"

    # Sign state with Phoenix token for CSRF protection
    state = sign_state(integration_id)

    params =
      URI.encode_query(%{
        client_id: client_id,
        scope: scopes,
        state: state,
        redirect_uri: redirect_uri
      })

    "#{@authorize_url}?#{params}"
  end

  @doc """
  Exchanges an authorization code for access tokens.

  ## Parameters

  - `code` - Authorization code from Slack OAuth callback
  - `redirect_uri` - Same redirect URI used in authorization request

  ## Returns

  - `{:ok, %{bot_token: token, team_id: id, bot_user_id: user_id, team_name: name}}`
  - `{:error, reason}` on failure
  """
  def exchange_code(code, redirect_uri) do
    config = slack_config()

    body = %{
      client_id: config[:client_id],
      client_secret: config[:client_secret],
      code: code,
      redirect_uri: redirect_uri
    }

    case Req.post(@token_url, form: body) do
      {:ok, %{status: 200, body: %{"ok" => true} = response}} ->
        {:ok,
         %{
           bot_token: response["access_token"],
           team_id: response["team"]["id"],
           team_name: response["team"]["name"],
           bot_user_id: response["bot_user_id"]
         }}

      {:ok, %{status: 200, body: %{"ok" => false, "error" => error}}} ->
        Logger.error("Slack OAuth failed: #{error}")
        {:error, {:oauth_error, error}}

      {:ok, %{status: status, body: body}} ->
        Logger.error("Slack OAuth HTTP error: status=#{status} body=#{inspect(body)}")
        {:error, {:http_error, status}}

      {:error, reason} ->
        Logger.error("Slack OAuth request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  @doc """
  Verifies and decodes the OAuth state parameter.

  ## Parameters

  - `state` - Signed state token from callback

  ## Returns

  - `{:ok, integration_id}` if valid and not expired
  - `{:error, :invalid_state}` if invalid or expired
  """
  def verify_state(state) do
    # Max age: 10 minutes
    case Phoenix.Token.verify(AgenticWeb.Endpoint, "slack_oauth", state, max_age: 600) do
      {:ok, integration_id} -> {:ok, integration_id}
      {:error, _reason} -> {:error, :invalid_state}
    end
  end

  # Private helpers

  defp sign_state(integration_id) do
    Phoenix.Token.sign(AgenticWeb.Endpoint, "slack_oauth", integration_id)
  end

  defp slack_config do
    Application.get_env(:agentic, :slack, [])
  end
end
