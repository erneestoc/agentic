defmodule AgenticWeb.IntegrationLive.IndexTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    %{org: org}
  end

  describe "Index" do
    test "mounts successfully and renders heading", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/integrations")

      assert html =~ "Connections"
      assert html =~ "Connect to messaging platforms, APIs, and external services"
    end

    test "shows empty state when no integrations exist", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/integrations")

      assert html =~ "No connections yet"
      assert html =~ "Connect WhatsApp, email, APIs, and more"
    end

    test "lists integrations for the organization", %{conn: conn, org: org} do
      insert(:integration,
        name: "My WhatsApp",
        type: "whatsapp",
        status: "active",
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/integrations")

      assert html =~ "My WhatsApp"
      assert html =~ "whatsapp"
      assert html =~ "active"
    end

    test "does not show integrations from other organizations", %{conn: conn} do
      other_org = insert(:organization)

      insert(:integration,
        name: "Other Org Integration",
        organization: other_org
      )

      {:ok, _view, html} = live(conn, ~p"/integrations")

      refute html =~ "Other Org Integration"
      assert html =~ "No connections yet"
    end

    test "renders New Connection button", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/integrations")

      assert html =~ "New Connection"
    end

    test "opens new connection modal via patch", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/integrations")

      html = view |> element(~s|a[href="/integrations/new"]|) |> render_click()

      assert html =~ "Add Connection"
      assert html =~ "Messaging Channels"
      assert html =~ "WhatsApp"
      assert html =~ "Email"
    end
  end
end
