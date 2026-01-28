defmodule AgenticWeb.ConversationLive.IndexTest do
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
      {:ok, _view, html} = live(conn, ~p"/conversations")

      assert html =~ "Conversations"
    end

    test "shows empty state when no conversations exist", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/conversations")

      assert html =~ "No conversations yet"
    end

    test "lists conversations for the organization", %{conn: conn, org: org} do
      insert(:conversation,
        channel: "whatsapp",
        external_id: "ext-test-123",
        status: "active",
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/conversations")

      assert html =~ "whatsapp"
      assert html =~ "ext-test-123"
      assert html =~ "active"
    end

    test "does not show conversations from other organizations", %{conn: conn} do
      other_org = insert(:organization)

      insert(:conversation,
        channel: "email",
        external_id: "other-org-conv",
        organization: other_org
      )

      {:ok, _view, html} = live(conn, ~p"/conversations")

      refute html =~ "other-org-conv"
      assert html =~ "No conversations yet"
    end

    test "renders status badges for different statuses", %{conn: conn, org: org} do
      insert(:conversation, status: "completed", organization: org)

      {:ok, _view, html} = live(conn, ~p"/conversations")

      assert html =~ "completed"
      assert html =~ "badge-info"
    end
  end
end
