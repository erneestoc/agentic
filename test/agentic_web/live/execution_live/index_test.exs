defmodule AgenticWeb.ExecutionLive.IndexTest do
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
      {:ok, _view, html} = live(conn, ~p"/executions")

      assert html =~ "Workflow Executions"
    end

    test "shows empty state when no executions exist", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/executions")

      assert html =~ "No executions yet"
      assert html =~ "Trigger a workflow to see execution history here"
    end

    test "lists executions for the organization", %{conn: conn, org: org} do
      workflow = insert(:workflow, organization: org)

      insert(:workflow_execution,
        status: "completed",
        workflow: workflow,
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/executions")

      assert html =~ "completed"
      assert html =~ "badge-success"
    end

    test "does not show executions from other organizations", %{conn: conn} do
      other_org = insert(:organization)
      other_workflow = insert(:workflow, organization: other_org)

      insert(:workflow_execution,
        status: "completed",
        workflow: other_workflow,
        organization: other_org
      )

      {:ok, _view, html} = live(conn, ~p"/executions")

      assert html =~ "No executions yet"
    end

    test "renders status badges for different statuses", %{conn: conn, org: org} do
      workflow = insert(:workflow, organization: org)

      insert(:workflow_execution, status: "failed", workflow: workflow, organization: org)

      {:ok, _view, html} = live(conn, ~p"/executions")

      assert html =~ "failed"
      assert html =~ "badge-error"
    end
  end
end
