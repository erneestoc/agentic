defmodule AgenticWeb.KnowledgeLive.ShowTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    # Create org for the user before tests (mirrors what the LiveView helper does on mount)
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    %{org: org}
  end

  describe "Show" do
    test "mounts successfully and renders source name", %{conn: conn, org: org} do
      source =
        insert(:knowledge_source,
          name: "Product FAQ",
          file_name: "faq.pdf",
          file_type: "pdf",
          status: "ready",
          chunk_count: 12,
          organization: org
        )

      {:ok, _view, html} = live(conn, ~p"/knowledge/#{source.id}")

      assert html =~ "Product FAQ"
      assert html =~ "faq.pdf"
      assert html =~ "Ready"
    end

    test "shows source metadata stats", %{conn: conn, org: org} do
      source =
        insert(:knowledge_source,
          name: "Docs Source",
          file_name: "docs.pdf",
          file_type: "pdf",
          status: "ready",
          chunk_count: 5,
          organization: org
        )

      {:ok, _view, html} = live(conn, ~p"/knowledge/#{source.id}")

      assert html =~ "PDF"
      assert html =~ "5"
      assert html =~ "ready"
    end

    test "raises when accessing source from another organization", %{conn: conn} do
      other_org = insert(:organization)

      source =
        insert(:knowledge_source,
          name: "Other Org Source",
          file_name: "secret.pdf",
          organization: other_org
        )

      assert_raise Ecto.NoResultsError, fn ->
        live(conn, ~p"/knowledge/#{source.id}")
      end
    end

    test "shows failed status with error message", %{conn: conn, org: org} do
      source =
        insert(:knowledge_source,
          name: "Failed Source",
          file_name: "broken.pdf",
          file_type: "pdf",
          status: "failed",
          error_message: "Document appears to be empty",
          organization: org
        )

      {:ok, _view, html} = live(conn, ~p"/knowledge/#{source.id}")

      assert html =~ "Failed"
      assert html =~ "Document appears to be empty"
    end

    test "shows processing status badge", %{conn: conn, org: org} do
      source =
        insert(:knowledge_source,
          name: "Processing Source",
          file_name: "processing.pdf",
          file_type: "pdf",
          status: "embedding",
          organization: org
        )

      {:ok, _view, html} = live(conn, ~p"/knowledge/#{source.id}")

      assert html =~ "Processing"
    end

    test "shows content chunks for ready source with chunks", %{conn: conn, org: org} do
      source =
        insert(:knowledge_source,
          name: "Chunked Source",
          file_name: "chunked.pdf",
          file_type: "pdf",
          status: "ready",
          chunk_count: 2,
          organization: org
        )

      insert(:knowledge_chunk,
        content: "First chunk of knowledge content",
        chunk_index: 0,
        knowledge_source: source
      )

      insert(:knowledge_chunk,
        content: "Second chunk of knowledge content",
        chunk_index: 1,
        knowledge_source: source
      )

      {:ok, _view, html} = live(conn, ~p"/knowledge/#{source.id}")

      assert html =~ "Content Chunks"
      assert html =~ "First chunk of knowledge content"
      assert html =~ "Second chunk of knowledge content"
      assert html =~ "Chunk #1"
      assert html =~ "Chunk #2"
    end

    test "shows back to knowledge bases link", %{conn: conn, org: org} do
      source =
        insert(:knowledge_source,
          name: "Nav Source",
          file_name: "nav.pdf",
          file_type: "pdf",
          status: "ready",
          organization: org
        )

      {:ok, _view, html} = live(conn, ~p"/knowledge/#{source.id}")

      assert html =~ "Back to Knowledge Bases"
    end
  end
end
