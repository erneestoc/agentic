defmodule AgenticWeb.ExecutionLive.ShowTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    %{org: org}
  end

  describe "Show" do
    test "mounts and shows execution details", %{conn: conn, org: org} do
      workflow = insert(:workflow, organization: org, name: "My Workflow")

      execution =
        insert(:workflow_execution,
          organization: org,
          workflow: workflow,
          status: "completed",
          trigger_data: %{"key" => "value"},
          result: %{"output" => "done"}
        )

      {:ok, _view, html} = live(conn, ~p"/executions/#{execution.id}")

      assert html =~ "Execution Details"
      assert html =~ "completed"
    end

    test "shows pending execution status", %{conn: conn, org: org} do
      workflow = insert(:workflow, organization: org)

      execution =
        insert(:workflow_execution,
          organization: org,
          workflow: workflow,
          status: "pending",
          trigger_data: %{}
        )

      {:ok, _view, html} = live(conn, ~p"/executions/#{execution.id}")

      assert html =~ "pending"
    end

    test "shows failed execution with error", %{conn: conn, org: org} do
      workflow = insert(:workflow, organization: org)

      execution =
        insert(:workflow_execution,
          organization: org,
          workflow: workflow,
          status: "failed",
          trigger_data: %{},
          error: "Something went wrong"
        )

      {:ok, _view, html} = live(conn, ~p"/executions/#{execution.id}")

      assert html =~ "failed"
      assert html =~ "Something went wrong"
    end

    test "shows trigger data section", %{conn: conn, org: org} do
      workflow = insert(:workflow, organization: org)

      execution =
        insert(:workflow_execution,
          organization: org,
          workflow: workflow,
          status: "pending",
          trigger_data: %{"message" => "hello"}
        )

      {:ok, _view, html} = live(conn, ~p"/executions/#{execution.id}")

      assert html =~ "Trigger Data"
    end

    test "shows node executions table", %{conn: conn, org: org} do
      workflow = insert(:workflow, organization: org)

      execution =
        insert(:workflow_execution,
          organization: org,
          workflow: workflow,
          status: "completed",
          trigger_data: %{}
        )

      {:ok, _view, html} = live(conn, ~p"/executions/#{execution.id}")

      assert html =~ "Node Executions"
    end

    test "shows Back navigation link", %{conn: conn, org: org} do
      workflow = insert(:workflow, organization: org)

      execution =
        insert(:workflow_execution,
          organization: org,
          workflow: workflow,
          status: "pending",
          trigger_data: %{}
        )

      {:ok, _view, html} = live(conn, ~p"/executions/#{execution.id}")

      assert html =~ "Back"
    end
  end
end
