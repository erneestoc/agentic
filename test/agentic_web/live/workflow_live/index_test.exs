defmodule AgenticWeb.WorkflowLive.IndexTest do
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
      {:ok, _view, html} = live(conn, ~p"/workflows")

      assert html =~ "Automations"
      assert html =~ "Visual workflows that automate tasks"
    end

    test "shows empty state when no workflows exist", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/workflows")

      assert html =~ "No automations yet"
      assert html =~ "Create your first automation to get started"
    end

    test "lists workflows for the organization", %{conn: conn, org: org} do
      insert(:workflow, name: "My Test Workflow", organization: org)

      {:ok, _view, html} = live(conn, ~p"/workflows")

      assert html =~ "My Test Workflow"
      assert html =~ "A test workflow"
    end

    test "shows workflow status badge", %{conn: conn, org: org} do
      insert(:active_workflow, name: "Active Flow", organization: org)

      {:ok, _view, html} = live(conn, ~p"/workflows")

      assert html =~ "Active Flow"
      assert html =~ "active"
    end

    test "does not show workflows from other organizations", %{conn: conn} do
      other_org = insert(:organization)
      insert(:workflow, name: "Other Org Workflow", organization: other_org)

      {:ok, _view, html} = live(conn, ~p"/workflows")

      refute html =~ "Other Org Workflow"
      assert html =~ "No automations yet"
    end

    test "shows New Automation button", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/workflows")

      assert html =~ "New Automation"
    end

    test "shows Open Builder link for existing workflow", %{conn: conn, org: org} do
      insert(:workflow, name: "Builder Test", organization: org)

      {:ok, _view, html} = live(conn, ~p"/workflows")

      assert html =~ "Open Builder"
    end

    test "deletes a workflow", %{conn: conn, org: org} do
      workflow = insert(:workflow, name: "Delete Me", organization: org)

      {:ok, view, html} = live(conn, ~p"/workflows")
      assert html =~ "Delete Me"

      view
      |> element(~s|button[phx-click="delete"][phx-value-id="#{workflow.id}"]|)
      |> render_click()

      html = render(view)
      refute html =~ "Delete Me"
    end
  end
end
