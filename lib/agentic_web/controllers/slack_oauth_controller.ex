defmodule AgenticWeb.SlackOAuthController do
  @moduledoc """
  Handles Slack OAuth app installation flow.

  Provides two endpoints:
  - `/api/slack/oauth/authorize` - Redirects to Slack authorization
  - `/api/slack/oauth/callback` - Handles OAuth callback and token exchange
  """

  use AgenticWeb, :controller

  alias Agentic.Integrations
  alias Agentic.Integrations.Slack.OAuth

  require Logger

  @doc """
  Initiates Slack OAuth flow by redirecting to Slack authorization page.

  Requires integration_id to associate the OAuth with an integration.
  """
  def authorize(conn, %{"integration_id" => integration_id}) do
    # Verify integration exists
    integration = Integrations.get_integration!(integration_id)

    redirect_uri = url(~p"/api/slack/oauth/callback")
    url = OAuth.authorize_url(integration.id, redirect_uri)

    redirect(conn, external: url)
  end

  def authorize(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "integration_id is required"})
  end

  @doc """
  Handles Slack OAuth callback.

  Exchanges authorization code for tokens and saves to integration.
  """
  def callback(conn, %{"code" => code, "state" => state}) do
    redirect_uri = url(~p"/api/slack/oauth/callback")

    with {:ok, integration_id} <- OAuth.verify_state(state),
         {:ok, tokens} <- OAuth.exchange_code(code, redirect_uri),
         integration <- Integrations.get_integration!(integration_id),
         {:ok, _} <- save_slack_tokens(integration, tokens) do
      # Redirect back to integration page
      redirect(conn, to: ~p"/integrations/#{integration_id}")
    else
      {:error, :invalid_state} ->
        Logger.warning("Slack OAuth failed: invalid state")

        conn
        |> put_flash(:error, "Invalid OAuth state - please try again")
        |> redirect(to: ~p"/integrations")

      {:error, reason} ->
        Logger.error("Slack OAuth failed: #{inspect(reason)}")

        conn
        |> put_flash(:error, "Slack authorization failed")
        |> redirect(to: ~p"/integrations")
    end
  end

  def callback(conn, %{"error" => error, "error_description" => description}) do
    Logger.warning("Slack OAuth denied: #{error} - #{description}")

    conn
    |> put_flash(:error, "Slack authorization was denied: #{description}")
    |> redirect(to: ~p"/integrations")
  end

  def callback(conn, %{"error" => error}) do
    Logger.warning("Slack OAuth denied: #{error}")

    conn
    |> put_flash(:error, "Slack authorization was denied")
    |> redirect(to: ~p"/integrations")
  end

  def callback(conn, _params) do
    conn
    |> put_flash(:error, "Invalid OAuth callback")
    |> redirect(to: ~p"/integrations")
  end

  # Saves Slack tokens to the integration
  # Updates config with team_id, bot_user_id and creates/updates credential with bot_token
  defp save_slack_tokens(integration, tokens) do
    # Update integration config with team info
    updated_config =
      (integration.config || %{})
      |> Map.put("team_id", tokens.team_id)
      |> Map.put("team_name", tokens.team_name)
      |> Map.put("bot_user_id", tokens.bot_user_id)

    # Store bot_token in credential system for secure storage
    credential_attrs = %{
      "name" => "Slack - #{tokens.team_name}",
      "credential_type" => "slack",
      "config" => %{
        "bot_token" => tokens.bot_token,
        "team_id" => tokens.team_id,
        "bot_user_id" => tokens.bot_user_id
      }
    }

    # Get organization for credential creation
    org = Agentic.Accounts.get_organization!(integration.organization_id)

    case integration.credential_id do
      nil ->
        # Create new credential
        case Agentic.Credentials.create_credential(org, credential_attrs) do
          {:ok, credential} ->
            # Update integration with credential reference and config
            Integrations.update_integration(integration, %{
              config: updated_config,
              credential_id: credential.id,
              status: "active"
            })

          {:error, reason} ->
            {:error, {:credential_create_failed, reason}}
        end

      credential_id ->
        # Update existing credential
        credential = Agentic.Credentials.get_credential!(credential_id)

        case Agentic.Credentials.update_credential(credential, credential_attrs) do
          {:ok, _} ->
            Integrations.update_integration(integration, %{
              config: updated_config,
              status: "active"
            })

          {:error, reason} ->
            {:error, {:credential_update_failed, reason}}
        end
    end
  end
end
