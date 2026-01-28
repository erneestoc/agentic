defmodule AgenticWeb.SlackOAuthControllerTest do
  use AgenticWeb.ConnCase, async: false

  import Agentic.Factory

  setup :register_and_log_in_user

  setup %{user: user} do
    {:ok, org} = Agentic.Accounts.create_organization(user, %{name: "Test Org"})
    %{org: org}
  end

  describe "authorize/2" do
    test "returns 400 when integration_id is missing", %{conn: conn} do
      conn = get(conn, ~p"/api/slack/oauth/authorize")

      assert json_response(conn, 400)["error"] == "integration_id is required"
    end

    test "redirects to Slack OAuth URL with valid integration", %{conn: conn, org: org} do
      integration = insert(:integration, organization: org, type: "slack")

      Application.put_env(:agentic, :slack,
        client_id: "test_client_id",
        client_secret: "test_secret"
      )

      on_exit(fn -> Application.delete_env(:agentic, :slack) end)

      conn = get(conn, ~p"/api/slack/oauth/authorize", %{"integration_id" => integration.id})

      assert redirected_to(conn) =~ "https://slack.com/oauth/v2/authorize"
      assert redirected_to(conn) =~ "client_id=test_client_id"
    end
  end

  describe "callback/2" do
    test "handles error callback from Slack", %{conn: conn} do
      conn =
        get(conn, ~p"/api/slack/oauth/callback", %{
          "error" => "access_denied",
          "error_description" => "User denied the request"
        })

      assert redirected_to(conn) =~ "/integrations"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "denied"
    end

    test "handles error callback without description", %{conn: conn} do
      conn =
        get(conn, ~p"/api/slack/oauth/callback", %{
          "error" => "access_denied"
        })

      assert redirected_to(conn) =~ "/integrations"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "denied"
    end

    test "handles callback with no valid params", %{conn: conn} do
      conn = get(conn, ~p"/api/slack/oauth/callback")

      assert redirected_to(conn) =~ "/integrations"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Invalid OAuth callback"
    end

    test "handles callback with invalid state", %{conn: conn} do
      conn =
        get(conn, ~p"/api/slack/oauth/callback", %{
          "code" => "test_code",
          "state" => "invalid_state_token"
        })

      assert redirected_to(conn) =~ "/integrations"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Invalid OAuth state"
    end
  end
end
