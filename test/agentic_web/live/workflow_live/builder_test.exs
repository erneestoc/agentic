defmodule AgenticWeb.WorkflowLive.BuilderTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    workflow = insert(:workflow, organization: org)
    _trigger = insert(:trigger_node, workflow: workflow)
    %{org: org, workflow: workflow}
  end

  describe "Builder" do
    test "mounts with valid workflow ID", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ workflow.name
    end

    test "renders workflow name in builder navbar", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ workflow.name
      assert html =~ "v1"
    end

    test "shows node palette with Add Nodes heading", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ "Add Nodes"
      assert html =~ "Drag nodes onto the canvas"
    end

    test "shows builder action buttons", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ "Save"
      assert html =~ "Test"
      assert html =~ "History"
    end

    test "shows Back link to workflows list", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ "Back"
    end

    test "shows flow canvas element", %{conn: conn, workflow: workflow} do
      {:ok, _view, html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      assert html =~ "flow-canvas"
    end

    test "toggle_test_panel event works", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      view |> element(~s|button[phx-click="toggle_test_panel"]|) |> render_click()

      # Test panel should now be visible
      assert render(view) =~ "Test Workflow"
    end

    test "toggle_version_history event works", %{conn: conn, workflow: workflow} do
      {:ok, view, _html} = live(conn, ~p"/workflows/#{workflow.id}/builder")

      view |> element(~s|button[phx-click="toggle_version_history"]|) |> render_click()

      # Version history should now be visible
      assert render(view) =~ "Version History"
    end
  end
end
