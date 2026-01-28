defmodule AgenticWeb.ConversationLive.ShowTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    %{org: org}
  end

  describe "Show" do
    test "mounts and shows conversation details", %{conn: conn, org: org} do
      conversation = insert(:conversation, organization: org, channel: "web", status: "active")

      {:ok, _view, html} = live(conn, ~p"/conversations/#{conversation.id}")

      assert html =~ "Conversation"
      assert html =~ "web"
      assert html =~ "active"
    end

    test "shows messages in conversation", %{conn: conn, org: org} do
      conversation = insert(:conversation, organization: org)
      insert(:message, conversation: conversation, role: "user", content: "Hello there")

      insert(:message,
        conversation: conversation,
        role: "assistant",
        content: "Hi, how can I help?"
      )

      {:ok, _view, html} = live(conn, ~p"/conversations/#{conversation.id}")

      assert html =~ "Hello there"
      assert html =~ "Hi, how can I help?"
      assert html =~ "User"
      assert html =~ "Assistant"
    end

    test "shows empty state when no messages", %{conn: conn, org: org} do
      conversation = insert(:conversation, organization: org)

      {:ok, _view, html} = live(conn, ~p"/conversations/#{conversation.id}")

      assert html =~ "No messages yet"
    end

    test "shows completed status badge", %{conn: conn, org: org} do
      conversation =
        insert(:conversation, organization: org, status: "completed")

      {:ok, _view, html} = live(conn, ~p"/conversations/#{conversation.id}")

      assert html =~ "completed"
    end

    test "shows Back navigation link", %{conn: conn, org: org} do
      conversation = insert(:conversation, organization: org)

      {:ok, _view, html} = live(conn, ~p"/conversations/#{conversation.id}")

      assert html =~ "Back"
    end
  end
end
