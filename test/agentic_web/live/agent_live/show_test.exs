defmodule AgenticWeb.AgentLive.ShowTest do
  use AgenticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    agent = insert(:agent, organization: org)
    %{org: org, agent: agent}
  end

  describe "Show" do
    test "mounts with agent ID and shows agent name", %{conn: conn, agent: agent} do
      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ agent.name
    end

    test "shows agent configuration details", %{conn: conn, org: org} do
      agent =
        insert(:agent,
          name: "Config Agent",
          model_provider: "openai_compatible",
          model_name: "gpt-4o",
          temperature: 0.5,
          system_prompt: "You are a test assistant.",
          organization: org
        )

      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ "Configuration"
      assert html =~ "openai_compatible"
      assert html =~ "gpt-4o"
      assert html =~ "0.5"
      assert html =~ "You are a test assistant."
    end

    test "shows System Prompt section", %{conn: conn, org: org} do
      agent =
        insert(:agent,
          name: "Prompt Agent",
          system_prompt: "Be helpful and kind.",
          organization: org
        )

      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ "System Prompt"
      assert html =~ "Be helpful and kind."
    end

    test "shows empty tools state", %{conn: conn, agent: agent} do
      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ "Tools"
      assert html =~ "No tools configured"
    end

    test "shows empty prompts state", %{conn: conn, agent: agent} do
      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ "Prompts"
      assert html =~ "No prompts configured"
    end

    test "shows Knowledge Sources section", %{conn: conn, agent: agent} do
      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ "Knowledge Sources"
      assert html =~ "No knowledge sources attached"
    end

    test "shows Commerce Settings section", %{conn: conn, agent: agent} do
      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ "Commerce Settings"
      assert html =~ "Enable Stripe payment tools"
    end

    test "shows Back to Agents link", %{conn: conn, agent: agent} do
      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ "Back to Agents"
    end

    test "shows active status badge for enabled agent", %{conn: conn, org: org} do
      agent = insert(:agent, name: "Enabled Agent", enabled: true, organization: org)

      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ "Active"
    end

    test "shows disabled status badge for disabled agent", %{conn: conn, org: org} do
      agent = insert(:agent, name: "Off Agent", enabled: false, organization: org)

      {:ok, _view, html} = live(conn, ~p"/agents/#{agent.id}")

      assert html =~ "Disabled"
    end
  end
end
