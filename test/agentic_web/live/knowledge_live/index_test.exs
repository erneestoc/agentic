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

    test "displays failed status badge and error message", %{conn: conn, org: org} do
      insert(:knowledge_source,
        name: "Failed Doc",
        file_name: "broken.pdf",
        file_type: "pdf",
        status: "failed",
        error_message: "Document appears to be empty",
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/knowledge")

      assert html =~ "Failed"
      assert html =~ "Document appears to be empty"
    end

    test "displays processing status with progress bar", %{conn: conn, org: org} do
      insert(:knowledge_source,
        name: "Processing Doc",
        file_name: "processing.pdf",
        file_type: "pdf",
        status: "chunking",
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/knowledge")

      assert html =~ "Processing"
      assert html =~ "Chunking content..."
    end

    test "displays chunk count for ready sources", %{conn: conn, org: org} do
      insert(:knowledge_source,
        name: "Chunked Doc",
        file_name: "chunked.pdf",
        file_type: "pdf",
        status: "ready",
        chunk_count: 42,
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/knowledge")

      assert html =~ "42 chunks"
    end

    test "displays markdown file type icon", %{conn: conn, org: org} do
      insert(:knowledge_source,
        name: "Markdown Doc",
        file_name: "readme.md",
        file_type: "markdown",
        status: "ready",
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/knowledge")

      assert html =~ "Markdown Doc"
    end

    test "displays text file type icon for unknown types", %{conn: conn, org: org} do
      insert(:knowledge_source,
        name: "Text Doc",
        file_name: "notes.txt",
        file_type: "text",
        status: "ready",
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/knowledge")

      assert html =~ "Text Doc"
    end

    test "deletes a knowledge source", %{conn: conn, org: org} do
      source =
        insert(:knowledge_source,
          name: "Delete Me",
          file_name: "delete.pdf",
          file_type: "pdf",
          status: "ready",
          organization: org
        )

      {:ok, view, html} = live(conn, ~p"/knowledge")
      assert html =~ "Delete Me"

      view
      |> element(~s|button[phx-click="delete"][phx-value-id="#{source.id}"]|)
      |> render_click()

      html = render(view)
      refute html =~ "Delete Me"
      assert html =~ "deleted successfully"
    end

    test "handles status_changed info message", %{conn: conn, org: org} do
      source =
        insert(:knowledge_source,
          name: "Updating Doc",
          file_name: "update.pdf",
          file_type: "pdf",
          status: "chunking",
          organization: org
        )

      {:ok, view, _html} = live(conn, ~p"/knowledge")

      # Simulate a status_changed message
      updated_source = %{source | status: "ready"}
      send(view.pid, {:status_changed, updated_source})

      html = render(view)
      assert html =~ "is ready!"
    end

    test "handles processing_failed info message", %{conn: conn, org: org} do
      source =
        insert(:knowledge_source,
          name: "Failing Doc",
          file_name: "fail.pdf",
          file_type: "pdf",
          status: "embedding",
          organization: org
        )

      {:ok, view, _html} = live(conn, ~p"/knowledge")

      # Simulate a processing_failed message
      failed_source = %{source | status: "failed", error_message: "Embedding API error"}
      send(view.pid, {:processing_failed, failed_source, "Embedding API error"})

      html = render(view)
      assert html =~ "Processing failed"
    end

    test "handles source_created info message", %{conn: conn, org: org} do
      {:ok, view, _html} = live(conn, ~p"/knowledge")

      new_source =
        insert(:knowledge_source,
          name: "New Upload",
          file_name: "new.pdf",
          file_type: "pdf",
          status: "uploading",
          organization: org
        )

      send(view.pid, {:source_created, new_source})

      html = render(view)
      assert html =~ "New Upload"
      assert html =~ "Uploading new.pdf..."
    end
  end
end
