defmodule Agentic.IntegrationsTest do
  use Agentic.DataCase, async: true

  import Agentic.Factory

  alias Agentic.Integrations

  setup do
    org = insert(:organization)
    %{org: org}
  end

  defp create_integration(org, attrs \\ %{}) do
    default = %{type: "http", name: "Test Integration"}
    {:ok, integration} = Integrations.create_integration(org, Map.merge(default, attrs))
    integration
  end

  ## Integration CRUD

  describe "list_integrations/1" do
    test "returns integrations for an organization", %{org: org} do
      integration = create_integration(org)
      other_org = insert(:organization)
      _other = create_integration(other_org, %{name: "Other Integration"})

      result = Integrations.list_integrations(org)

      assert length(result) == 1
      assert hd(result).id == integration.id
    end

    test "returns integrations ordered by name", %{org: org} do
      create_integration(org, %{name: "Zebra"})
      create_integration(org, %{name: "Alpha"})

      result = Integrations.list_integrations(org)

      assert [%{name: "Alpha"}, %{name: "Zebra"}] = result
    end

    test "returns empty list when org has no integrations", %{org: org} do
      assert Integrations.list_integrations(org) == []
    end
  end

  describe "list_integrations_by_type/2" do
    test "filters by type", %{org: org} do
      http = create_integration(org, %{name: "HTTP One", type: "http"})
      _email = create_integration(org, %{name: "Email One", type: "email"})

      result = Integrations.list_integrations_by_type(org, "http")

      assert length(result) == 1
      assert hd(result).id == http.id
    end
  end

  describe "list_active_integrations/1" do
    test "returns only active integrations", %{org: org} do
      active = create_integration(org, %{name: "Active", status: "active"})
      _inactive = create_integration(org, %{name: "Inactive"})

      result = Integrations.list_active_integrations(org)

      assert length(result) == 1
      assert hd(result).id == active.id
    end
  end

  describe "get_integration!/1" do
    test "returns integration by id", %{org: org} do
      integration = create_integration(org)

      result = Integrations.get_integration!(integration.id)

      assert result.id == integration.id
    end

    test "raises on missing id" do
      assert_raise Ecto.NoResultsError, fn ->
        Integrations.get_integration!(Ecto.UUID.generate())
      end
    end
  end

  describe "get_integration_by_webhook_token/1" do
    test "returns integration by webhook token", %{org: org} do
      integration = create_integration(org)

      result = Integrations.get_integration_by_webhook_token(integration.webhook_token)

      assert result.id == integration.id
    end

    test "returns nil for unknown token" do
      assert Integrations.get_integration_by_webhook_token("unknown-token") == nil
    end
  end

  describe "create_integration/2" do
    test "creates integration with valid attrs", %{org: org} do
      attrs = %{
        type: "http",
        name: "New HTTP Integration",
        config: %{"url" => "https://example.com"}
      }

      assert {:ok, integration} = Integrations.create_integration(org, attrs)

      assert integration.name == "New HTTP Integration"
      assert integration.type == "http"
      assert integration.status == "inactive"
      assert integration.organization_id == org.id
      assert integration.webhook_token != nil
    end

    test "returns error with invalid attrs", %{org: org} do
      assert {:error, changeset} = Integrations.create_integration(org, %{})

      assert %{type: ["can't be blank"], name: ["can't be blank"]} = errors_on(changeset)
    end

    test "returns error with invalid type", %{org: org} do
      assert {:error, changeset} =
               Integrations.create_integration(org, %{type: "invalid", name: "Bad"})

      assert %{type: ["is invalid"]} = errors_on(changeset)
    end

    test "auto-generates webhook token", %{org: org} do
      {:ok, integration} =
        Integrations.create_integration(org, %{type: "http", name: "Webhook Test"})

      assert is_binary(integration.webhook_token)
      assert String.length(integration.webhook_token) > 10
    end
  end

  describe "update_integration/2" do
    test "updates integration attributes", %{org: org} do
      integration = create_integration(org)

      assert {:ok, updated} = Integrations.update_integration(integration, %{name: "Updated"})

      assert updated.name == "Updated"
    end

    test "updates integration config", %{org: org} do
      integration = create_integration(org)

      assert {:ok, updated} =
               Integrations.update_integration(integration, %{
                 config: %{"url" => "https://new.example.com"}
               })

      assert updated.config == %{"url" => "https://new.example.com"}
    end
  end

  describe "activate_integration/1" do
    test "sets status to active", %{org: org} do
      integration = create_integration(org)

      assert integration.status == "inactive"
      assert {:ok, activated} = Integrations.activate_integration(integration)
      assert activated.status == "active"
    end
  end

  describe "deactivate_integration/1" do
    test "sets status to inactive", %{org: org} do
      integration = create_integration(org, %{status: "active"})

      assert {:ok, deactivated} = Integrations.deactivate_integration(integration)

      assert deactivated.status == "inactive"
    end
  end

  describe "mark_error/2" do
    test "sets status to error and stores error message", %{org: org} do
      integration = create_integration(org, %{status: "active"})

      assert {:ok, errored} = Integrations.mark_error(integration, "Connection failed")

      assert errored.status == "error"
      assert errored.config["last_error"] == "Connection failed"
    end
  end

  describe "touch_synced/1" do
    test "updates last_synced_at timestamp", %{org: org} do
      integration = create_integration(org)
      assert integration.last_synced_at == nil

      assert {:ok, synced} = Integrations.touch_synced(integration)

      assert synced.last_synced_at != nil
    end
  end

  describe "delete_integration/1" do
    test "deletes integration", %{org: org} do
      integration = create_integration(org)

      assert {:ok, _deleted} = Integrations.delete_integration(integration)

      assert_raise Ecto.NoResultsError, fn ->
        Integrations.get_integration!(integration.id)
      end
    end
  end

  describe "change_integration/2" do
    test "returns changeset", %{org: org} do
      integration = create_integration(org)

      assert %Ecto.Changeset{} = Integrations.change_integration(integration)
    end

    test "returns changeset with attrs", %{org: org} do
      integration = create_integration(org)

      changeset = Integrations.change_integration(integration, %{name: "Changed"})

      assert changeset.changes.name == "Changed"
    end
  end

  ## Email Inboxes

  describe "email inbox CRUD" do
    setup %{org: org} do
      integration = create_integration(org, %{type: "email", name: "Email Integration"})
      %{integration: integration}
    end

    test "create_email_inbox/3 creates an inbox", %{integration: integration} do
      attrs = %{
        email_address: "inbox@example.com",
        imap_host: "imap.example.com",
        imap_port: 993,
        imap_username: "user@example.com"
      }

      assert {:ok, inbox} = Integrations.create_email_inbox(integration, attrs)

      assert inbox.email_address == "inbox@example.com"
      assert inbox.imap_host == "imap.example.com"
      assert inbox.integration_id == integration.id
    end

    test "create_email_inbox/3 with password encrypts password", %{integration: integration} do
      attrs = %{email_address: "secure@example.com"}

      assert {:ok, inbox} = Integrations.create_email_inbox(integration, attrs, "secret-password")

      assert inbox.imap_password_encrypted != nil
      assert is_binary(inbox.imap_password_encrypted)
    end

    test "list_email_inboxes/1 returns inboxes for integration", %{integration: integration} do
      {:ok, _inbox} =
        Integrations.create_email_inbox(integration, %{email_address: "a@example.com"})

      {:ok, _inbox2} =
        Integrations.create_email_inbox(integration, %{email_address: "b@example.com"})

      result = Integrations.list_email_inboxes(integration)

      assert length(result) == 2
    end

    test "get_email_inbox!/1 returns inbox by id", %{integration: integration} do
      {:ok, inbox} =
        Integrations.create_email_inbox(integration, %{email_address: "get@example.com"})

      result = Integrations.get_email_inbox!(inbox.id)

      assert result.id == inbox.id
    end

    test "get_email_inbox_by_address/1 returns inbox by email", %{integration: integration} do
      {:ok, inbox} =
        Integrations.create_email_inbox(integration, %{email_address: "find@example.com"})

      result = Integrations.get_email_inbox_by_address("find@example.com")

      assert result.id == inbox.id
    end

    test "get_email_inbox_by_address/1 returns nil for unknown email" do
      assert Integrations.get_email_inbox_by_address("unknown@example.com") == nil
    end

    test "update_email_inbox/2 updates inbox", %{integration: integration} do
      {:ok, inbox} =
        Integrations.create_email_inbox(integration, %{email_address: "update@example.com"})

      assert {:ok, updated} = Integrations.update_email_inbox(inbox, %{imap_host: "new.imap.com"})

      assert updated.imap_host == "new.imap.com"
    end

    test "update_email_inbox_password/2 updates password", %{integration: integration} do
      {:ok, inbox} =
        Integrations.create_email_inbox(integration, %{email_address: "pwd@example.com"})

      assert {:ok, updated} = Integrations.update_email_inbox_password(inbox, "new-password")

      assert updated.imap_password_encrypted != nil
    end

    test "update_last_uid/2 updates last processed UID", %{integration: integration} do
      {:ok, inbox} =
        Integrations.create_email_inbox(integration, %{email_address: "uid@example.com"})

      assert {:ok, updated} = Integrations.update_last_uid(inbox, 42)

      assert updated.last_uid == 42
    end

    test "enable_polling/1 and disable_polling/1", %{integration: integration} do
      {:ok, inbox} =
        Integrations.create_email_inbox(integration, %{
          email_address: "poll@example.com",
          polling_enabled: false
        })

      assert {:ok, enabled} = Integrations.enable_polling(inbox)
      assert enabled.polling_enabled == true

      assert {:ok, disabled} = Integrations.disable_polling(enabled)
      assert disabled.polling_enabled == false
    end

    test "delete_email_inbox/1 deletes inbox", %{integration: integration} do
      {:ok, inbox} =
        Integrations.create_email_inbox(integration, %{email_address: "del@example.com"})

      assert {:ok, _deleted} = Integrations.delete_email_inbox(inbox)

      assert_raise Ecto.NoResultsError, fn ->
        Integrations.get_email_inbox!(inbox.id)
      end
    end

    test "change_email_inbox/2 returns changeset", %{integration: integration} do
      {:ok, inbox} =
        Integrations.create_email_inbox(integration, %{email_address: "cs@example.com"})

      assert %Ecto.Changeset{} = Integrations.change_email_inbox(inbox)
    end
  end

  ## WhatsApp, SMS, Slack config helpers

  describe "get_whatsapp_config/1" do
    test "returns integration config when no credential", %{org: org} do
      integration =
        create_integration(org, %{
          type: "whatsapp",
          name: "WhatsApp",
          config: %{"phone_id" => "123", "token" => "abc"}
        })

      result = Integrations.get_whatsapp_config(integration)

      assert result == %{"phone_id" => "123", "token" => "abc"}
    end

    test "returns error for non-whatsapp integration", %{org: org} do
      integration = create_integration(org, %{type: "http", name: "HTTP"})

      assert {:error, :not_whatsapp_integration} = Integrations.get_whatsapp_config(integration)
    end

    test "returns credential config when credential exists", %{org: org} do
      credential = insert(:credential, organization: org, provider: "whatsapp")

      {:ok, integration} =
        Integrations.create_integration(org, %{
          type: "whatsapp",
          name: "WhatsApp With Cred",
          config: %{"fallback" => "true"},
          credential_id: credential.id
        })

      result = Integrations.get_whatsapp_config(integration)

      # Should return decrypted credential config
      assert is_map(result)
      assert result["api_key"] == "sk-test-key-123"
    end
  end

  describe "get_sms_config/1" do
    test "returns integration config when no credential", %{org: org} do
      integration =
        create_integration(org, %{
          type: "sms",
          name: "SMS",
          config: %{"account_sid" => "AC123"}
        })

      result = Integrations.get_sms_config(integration)

      assert result == %{"account_sid" => "AC123"}
    end

    test "returns error for non-sms integration", %{org: org} do
      integration = create_integration(org, %{type: "http", name: "HTTP"})

      assert {:error, :not_sms_integration} = Integrations.get_sms_config(integration)
    end
  end

  describe "get_slack_config/1" do
    test "returns integration config when no credential", %{org: org} do
      integration =
        create_integration(org, %{
          type: "slack",
          name: "Slack",
          config: %{"bot_token" => "xoxb-123"}
        })

      result = Integrations.get_slack_config(integration)

      assert result == %{"bot_token" => "xoxb-123"}
    end

    test "returns error for non-slack integration", %{org: org} do
      integration = create_integration(org, %{type: "http", name: "HTTP"})

      assert {:error, :not_slack_integration} = Integrations.get_slack_config(integration)
    end
  end

  describe "get_slack_integration_by_team/1" do
    test "finds slack integration by team_id", %{org: org} do
      integration =
        create_integration(org, %{
          type: "slack",
          name: "Slack Team",
          config: %{"team_id" => "T12345"}
        })

      result = Integrations.get_slack_integration_by_team("T12345")

      assert result.id == integration.id
    end

    test "returns nil for unknown team_id" do
      assert Integrations.get_slack_integration_by_team("TUNKNOWN") == nil
    end
  end
end
