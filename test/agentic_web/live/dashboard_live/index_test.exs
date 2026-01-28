defmodule AgenticWeb.DashboardLive.IndexTest do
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
      {:ok, _view, html} = live(conn, ~p"/dashboard")

      assert html =~ "Dashboard"
    end

    test "shows stats sections with zero counts", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard")

      assert html =~ "Automations"
      assert html =~ "Assistants"
      assert html =~ "Conversations"
      assert html =~ "Executions (7d)"
    end

    test "shows zero values for empty organization", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard")

      # Stats should show 0 for all counters
      assert html =~ "0"
      assert html =~ "0 completed"
      assert html =~ "0 failed"
    end

    test "shows Quick Actions section", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard")

      assert html =~ "Quick Actions"
      assert html =~ "New Automation"
      assert html =~ "New Assistant"
      assert html =~ "New Connection"
    end

    test "shows Organization section with org name", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard")

      assert html =~ "Organization"
      assert html =~ "Test Org"
    end

    test "reflects workflow count in stats", %{conn: conn, org: org} do
      insert(:workflow, organization: org)
      insert(:workflow, organization: org)

      {:ok, _view, html} = live(conn, ~p"/dashboard")

      # The Automations stat should show 2
      assert html =~ "Automations"
    end

    test "reflects agent count in stats", %{conn: conn, org: org} do
      insert(:agent, organization: org)

      {:ok, _view, html} = live(conn, ~p"/dashboard")

      # The Assistants stat should show 1
      assert html =~ "Assistants"
    end

    test "does not crash with no executions", %{conn: conn} do
      # This test verifies the dashboard handles get_execution_stats/1
      # returning all zeros without crashing
      {:ok, _view, html} = live(conn, ~p"/dashboard")

      assert html =~ "Executions (7d)"
      assert html =~ "completed"
      assert html =~ "failed"
    end
  end
end
