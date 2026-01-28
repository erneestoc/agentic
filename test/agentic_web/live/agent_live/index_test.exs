defmodule AgenticWeb.AgentLive.IndexTest do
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
      {:ok, _view, html} = live(conn, ~p"/agents")

      assert html =~ "Assistants"
      assert html =~ "AI-powered assistants"
    end

    test "shows empty state when no agents exist", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/agents")

      assert html =~ "No assistants yet"
      assert html =~ "Create your first assistant to get started"
    end

    test "lists agents for the organization", %{conn: conn, org: org} do
      insert(:agent, name: "My Test Agent", description: "A helpful bot", organization: org)

      {:ok, _view, html} = live(conn, ~p"/agents")

      assert html =~ "My Test Agent"
      assert html =~ "A helpful bot"
    end

    test "shows agent status badge", %{conn: conn, org: org} do
      insert(:agent, name: "Active Agent", enabled: true, organization: org)

      {:ok, _view, html} = live(conn, ~p"/agents")

      assert html =~ "Active Agent"
      assert html =~ "Active"
    end

    test "shows disabled badge for disabled agent", %{conn: conn, org: org} do
      insert(:agent, name: "Disabled Agent", enabled: false, organization: org)

      {:ok, _view, html} = live(conn, ~p"/agents")

      assert html =~ "Disabled Agent"
      assert html =~ "Disabled"
    end

    test "shows model provider and name", %{conn: conn, org: org} do
      insert(:agent,
        name: "GPT Agent",
        model_provider: "openai_compatible",
        model_name: "gpt-4o-mini",
        organization: org
      )

      {:ok, _view, html} = live(conn, ~p"/agents")

      assert html =~ "openai_compatible"
      assert html =~ "gpt-4o-mini"
    end

    test "does not show agents from other organizations", %{conn: conn} do
      other_org = insert(:organization)
      insert(:agent, name: "Other Org Agent", organization: other_org)

      {:ok, _view, html} = live(conn, ~p"/agents")

      refute html =~ "Other Org Agent"
      assert html =~ "No assistants yet"
    end

    test "shows New Assistant button", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/agents")

      assert html =~ "New Assistant"
    end

    test "deletes an agent", %{conn: conn, org: org} do
      agent = insert(:agent, name: "Delete Me", organization: org)

      {:ok, view, html} = live(conn, ~p"/agents")
      assert html =~ "Delete Me"

      view
      |> element(~s|button[phx-click="delete"][phx-value-id="#{agent.id}"]|)
      |> render_click()

      html = render(view)
      refute html =~ "Delete Me"
    end
  end
end
