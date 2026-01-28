defmodule AgenticWeb.IntegrationLive.ShowTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    %{org: org}
  end

  describe "Show" do
    test "mounts and shows integration details", %{conn: conn, org: org} do
      integration =
        insert(:integration,
          organization: org,
          name: "WhatsApp Prod",
          type: "whatsapp",
          status: "active"
        )

      {:ok, _view, html} = live(conn, ~p"/integrations/#{integration.id}")

      assert html =~ "WhatsApp Prod"
      assert html =~ "whatsapp"
      assert html =~ "active"
    end

    test "shows webhook URL", %{conn: conn, org: org} do
      integration = insert(:integration, organization: org)

      {:ok, _view, html} = live(conn, ~p"/integrations/#{integration.id}")

      assert html =~ "/api/webhooks/"
      assert html =~ integration.webhook_token
    end

    test "shows inactive integration status", %{conn: conn, org: org} do
      integration =
        insert(:integration, organization: org, status: "inactive")

      {:ok, _view, html} = live(conn, ~p"/integrations/#{integration.id}")

      assert html =~ "inactive"
      assert html =~ "Activate"
    end

    test "shows active integration with deactivate button", %{conn: conn, org: org} do
      integration =
        insert(:integration, organization: org, status: "active")

      {:ok, _view, html} = live(conn, ~p"/integrations/#{integration.id}")

      assert html =~ "Deactivate"
    end

    test "shows Back navigation link", %{conn: conn, org: org} do
      integration = insert(:integration, organization: org)

      {:ok, _view, html} = live(conn, ~p"/integrations/#{integration.id}")

      assert html =~ "Back"
    end

    test "shows configuration section", %{conn: conn, org: org} do
      integration = insert(:integration, organization: org)

      {:ok, _view, html} = live(conn, ~p"/integrations/#{integration.id}")

      assert html =~ "Configuration"
      assert html =~ "Type"
      assert html =~ "Webhook URL"
    end
  end
end
