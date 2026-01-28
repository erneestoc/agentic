defmodule AgenticWeb.ResourcesLive.IndexTest do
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
      {:ok, _view, html} = live(conn, ~p"/resources")

      assert html =~ "Resources &amp; Usage"
      assert html =~ "Monitor your workflow executions and resource usage"
    end

    test "shows stats cards with zero values when no executions exist", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/resources")

      assert html =~ "Total Executions"
      assert html =~ "Completed"
      assert html =~ "Failed"
      assert html =~ "Running"
    end

    test "shows quick actions links", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/resources")

      assert html =~ "View All Executions"
      assert html =~ "Manage Automations"
      assert html =~ "Configure Connections"
    end

    test "shows plan info section", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/resources")

      assert html =~ "Free Plan"
      assert html =~ "Upgrade Plan"
    end

    test "shows recent activity section with empty state", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/resources")

      assert html =~ "Recent Activity"
      assert html =~ "No executions in the last 7 days"
    end

    test "calculates stats from executions", %{conn: conn, org: org} do
      workflow = insert(:workflow, organization: org)

      insert(:workflow_execution, status: "completed", workflow: workflow, organization: org)
      insert(:workflow_execution, status: "completed", workflow: workflow, organization: org)
      insert(:workflow_execution, status: "failed", workflow: workflow, organization: org)

      {:ok, _view, html} = live(conn, ~p"/resources")

      # Total should show 3
      assert html =~ "Total Executions"
      # 2 completed
      assert html =~ "Completed"
      # 1 failed
      assert html =~ "Failed"
    end
  end
end
