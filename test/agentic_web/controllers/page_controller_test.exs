defmodule AgenticWeb.PageControllerTest do
  use AgenticWeb.ConnCase

  test "GET / shows landing page for unauthenticated users", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Build AI-Powered Automations"
  end

  test "GET / redirects authenticated users to workflows", %{conn: conn} do
    user = Agentic.AccountsFixtures.user_fixture()

    conn =
      conn
      |> log_in_user(user)
      |> get(~p"/")

    assert redirected_to(conn) == ~p"/workflows"
  end
end
