defmodule AgenticWeb.PageController do
  use AgenticWeb, :controller

  def home(conn, _params) do
    if conn.assigns[:current_scope] do
      redirect(conn, to: ~p"/workflows")
    else
      render(conn, :home)
    end
  end
end
