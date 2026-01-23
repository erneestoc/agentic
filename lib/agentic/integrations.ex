defmodule Agentic.Integrations do
  @moduledoc """
  The Integrations context manages external service connections
  like WhatsApp, email, and HTTP webhooks.
  """

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.Integrations.{Integration, EmailInbox}
  alias Agentic.Accounts.Organization

  ## Integrations

  @doc """
  Lists all integrations for an organization.
  """
  def list_integrations(%Organization{} = org) do
    Integration
    |> where([i], i.organization_id == ^org.id)
    |> order_by([i], asc: i.name)
    |> Repo.all()
  end

  @doc """
  Lists integrations by type for an organization.
  """
  def list_integrations_by_type(%Organization{} = org, type) do
    Integration
    |> where([i], i.organization_id == ^org.id and i.type == ^type)
    |> order_by([i], asc: i.name)
    |> Repo.all()
  end

  @doc """
  Lists active integrations for an organization.
  """
  def list_active_integrations(%Organization{} = org) do
    Integration
    |> where([i], i.organization_id == ^org.id and i.status == "active")
    |> order_by([i], asc: i.name)
    |> Repo.all()
  end

  @doc """
  Gets a single integration.

  Raises `Ecto.NoResultsError` if the Integration does not exist.
  """
  def get_integration!(id), do: Repo.get!(Integration, id)

  @doc """
  Gets an integration by webhook token.
  """
  def get_integration_by_webhook_token(token) do
    Repo.get_by(Integration, webhook_token: token)
  end

  @doc """
  Creates an integration.
  """
  def create_integration(%Organization{} = org, attrs) do
    %Integration{organization_id: org.id}
    |> Integration.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates an integration.
  """
  def update_integration(%Integration{} = integration, attrs) do
    integration
    |> Integration.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Activates an integration.
  """
  def activate_integration(%Integration{} = integration) do
    update_integration(integration, %{status: "active"})
  end

  @doc """
  Deactivates an integration.
  """
  def deactivate_integration(%Integration{} = integration) do
    update_integration(integration, %{status: "inactive"})
  end

  @doc """
  Marks an integration as having an error.
  """
  def mark_error(%Integration{} = integration, error_message) do
    config = Map.put(integration.config || %{}, "last_error", error_message)
    update_integration(integration, %{status: "error", config: config})
  end

  @doc """
  Updates the last synced timestamp.
  """
  def touch_synced(%Integration{} = integration) do
    update_integration(integration, %{last_synced_at: DateTime.utc_now(:second)})
  end

  @doc """
  Deletes an integration.
  """
  def delete_integration(%Integration{} = integration) do
    Repo.delete(integration)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking integration changes.
  """
  def change_integration(%Integration{} = integration, attrs \\ %{}) do
    Integration.changeset(integration, attrs)
  end

  ## Email Inboxes

  @doc """
  Lists all email inboxes for an integration.
  """
  def list_email_inboxes(%Integration{} = integration) do
    EmailInbox
    |> where([e], e.integration_id == ^integration.id)
    |> Repo.all()
  end

  @doc """
  Gets a single email inbox.
  """
  def get_email_inbox!(id), do: Repo.get!(EmailInbox, id)

  @doc """
  Gets an email inbox by email address.
  """
  def get_email_inbox_by_address(email_address) do
    Repo.get_by(EmailInbox, email_address: email_address)
  end

  @doc """
  Creates an email inbox.
  """
  def create_email_inbox(%Integration{} = integration, attrs, password \\ nil) do
    Repo.transact(fn ->
      with {:ok, inbox} <-
             %EmailInbox{integration_id: integration.id}
             |> EmailInbox.changeset(attrs)
             |> Repo.insert() do
        if password do
          inbox
          |> EmailInbox.password_changeset(password)
          |> Repo.update()
        else
          {:ok, inbox}
        end
      end
    end)
  end

  @doc """
  Updates an email inbox.
  """
  def update_email_inbox(%EmailInbox{} = inbox, attrs) do
    inbox
    |> EmailInbox.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Updates the email inbox password.
  """
  def update_email_inbox_password(%EmailInbox{} = inbox, password) do
    inbox
    |> EmailInbox.password_changeset(password)
    |> Repo.update()
  end

  @doc """
  Updates the last processed UID.
  """
  def update_last_uid(%EmailInbox{} = inbox, uid) do
    update_email_inbox(inbox, %{last_uid: uid})
  end

  @doc """
  Enables polling for an email inbox.
  """
  def enable_polling(%EmailInbox{} = inbox) do
    update_email_inbox(inbox, %{polling_enabled: true})
  end

  @doc """
  Disables polling for an email inbox.
  """
  def disable_polling(%EmailInbox{} = inbox) do
    update_email_inbox(inbox, %{polling_enabled: false})
  end

  @doc """
  Deletes an email inbox.
  """
  def delete_email_inbox(%EmailInbox{} = inbox) do
    Repo.delete(inbox)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking email inbox changes.
  """
  def change_email_inbox(%EmailInbox{} = inbox, attrs \\ %{}) do
    EmailInbox.changeset(inbox, attrs)
  end

  ## WhatsApp Helpers

  @doc """
  Gets the WhatsApp config for an integration.

  Returns the credential config if available, otherwise falls back to integration.config.
  """
  def get_whatsapp_config(%Integration{type: "whatsapp"} = integration) do
    credential =
      if integration.credential_id do
        Agentic.Credentials.get_credential!(integration.credential_id)
      else
        nil
      end

    if credential do
      case Agentic.Credentials.get_config(credential) do
        {:ok, config} -> config
        {:error, _reason} -> integration.config
      end
    else
      integration.config
    end
  end

  def get_whatsapp_config(_), do: {:error, :not_whatsapp_integration}

  ## SMS Helpers

  @doc """
  Gets the SMS config for an integration.

  Returns the credential config if available, otherwise falls back to integration.config.
  Config should contain: account_sid, auth_token, from_number
  """
  def get_sms_config(%Integration{type: "sms"} = integration) do
    credential =
      if integration.credential_id do
        Agentic.Credentials.get_credential!(integration.credential_id)
      else
        nil
      end

    if credential do
      case Agentic.Credentials.get_config(credential) do
        {:ok, config} -> config
        {:error, _reason} -> integration.config
      end
    else
      integration.config
    end
  end

  def get_sms_config(_), do: {:error, :not_sms_integration}

  ## Slack Helpers

  @doc """
  Gets the Slack config for an integration.

  Returns the credential config if available, otherwise falls back to integration.config.
  Config should contain: bot_token, team_id, bot_user_id
  """
  def get_slack_config(%Integration{type: "slack"} = integration) do
    credential =
      if integration.credential_id do
        Agentic.Credentials.get_credential!(integration.credential_id)
      else
        nil
      end

    if credential do
      case Agentic.Credentials.get_config(credential) do
        {:ok, config} -> config
        {:error, _reason} -> integration.config
      end
    else
      integration.config
    end
  end

  def get_slack_config(_), do: {:error, :not_slack_integration}

  @doc """
  Gets a Slack integration by team ID.

  Used to find the integration for incoming Slack events.
  """
  def get_slack_integration_by_team(team_id) do
    Integration
    |> where([i], i.type == "slack")
    |> where([i], fragment("?->>'team_id' = ?", i.config, ^team_id))
    |> Repo.one()
  end
end
