defmodule AgenticWeb.KnowledgeLive.IndexTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    # Create org for the user before tests (mirrors what the LiveView helper does on mount)
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    %{org: org}
  end

  describe "Index" do
    test "mounts successfully and renders heading", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/knowledge")

      assert html =~ "Knowledge Bases"
      assert html =~ "Upload documents to create searchable knowledge"
    end

    test "shows empty state when no knowledge sources exist", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/knowledge")

      assert html =~ "No knowledge bases yet"
      assert html =~ "Upload your first document"
    end

    test "displays knowledge source in list when one exists for user org", %{conn: conn, org: org} do
      insert(:knowledge_source,
        name: "My Test Document",
        file_name: "test_doc.pdf",
        file_type: "pdf",
        status: "ready",
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/knowledge")

      assert html =~ "My Test Document"
      assert html =~ "test_doc.pdf"
      assert html =~ "Ready"
    end

    test "does not show sources from other organizations", %{conn: conn} do
      other_org = insert(:organization)

      insert(:knowledge_source,
        name: "Other Org Document",
        file_name: "other.pdf",
        organization: other_org
      )

      {:ok, _view, html} = live(conn, ~p"/knowledge")

      refute html =~ "Other Org Document"
      assert html =~ "No knowledge bases yet"
    end
  end
end
