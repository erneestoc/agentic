defmodule AgenticWeb.TemplateBrowserLiveTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  setup :register_and_log_in_user

  setup %{user: user} do
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    %{org: org}
  end

  describe "TemplateBrowserLive" do
    test "mounts successfully and renders heading", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/templates")

      assert html =~ "Workflow Templates"
      assert html =~ "Start with a pre-built workflow and customize it"
    end

    test "shows featured templates section", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/templates")

      assert html =~ "Featured Templates"
    end

    test "shows all templates section", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/templates")

      assert html =~ "All Templates"
    end

    test "renders template cards with Use Template buttons", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/templates")

      assert html =~ "Use Template"
    end

    test "shows category filter dropdown", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/templates")

      assert html =~ "All Categories"
    end

    test "shows search input", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/templates")

      assert html =~ "Search templates..."
    end

    test "filters templates by category", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/templates")

      # Initially shows featured section and all templates
      assert html =~ "Featured Templates"
      assert html =~ "All Templates"

      # Filter by a valid category (marketing is defined in WorkflowTemplates)
      view |> element("select") |> render_change(%{"category" => "marketing"})

      # After filtering, the category heading should appear
      html = render(view)
      assert html =~ "Marketing"
    end

    test "shows back to workflows link", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/templates")

      assert html =~ "Back to Workflows"
    end
  end
end
