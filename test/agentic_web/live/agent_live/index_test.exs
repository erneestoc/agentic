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
      assert html =~ "Create AI-powered assistants that can chat, answer questions, and use tools"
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

  describe "New agent form" do
    test "renders new agent form", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/agents/new")

      assert html =~ "New Assistant"
      assert html =~ "Name"
      assert html =~ "Description"
      assert html =~ "Model Provider"
      assert html =~ "Model Name"
      assert html =~ "System Prompt"
      assert html =~ "Save Agent"
    end

    test "validates agent form on change", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/agents/new")

      view
      |> form("#agent-form", agent: %{name: ""})
      |> render_change()

      # Form should still be rendered
      assert render(view) =~ "Save Agent"
    end

    test "creates agent via form submit", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/agents/new")

      view
      |> form("#agent-form",
        agent: %{
          name: "New Test Agent",
          description: "Test description",
          model_provider: "openai_compatible",
          model_name: "gpt-4o"
        }
      )
      |> render_submit()

      # Should patch back to agents index
      assert_patch(view, "/agents")
    end
  end

  describe "Edit agent form" do
    test "renders edit agent form", %{conn: conn, org: org} do
      agent = insert(:agent, name: "Edit Me", organization: org)

      {:ok, _view, html} = live(conn, ~p"/agents/#{agent}/edit")

      assert html =~ "Edit Assistant"
      assert html =~ "Edit Me"
    end
  end
end
