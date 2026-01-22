defmodule AgenticWeb.UserSessionHTML do
  use AgenticWeb, :html

  embed_templates "user_session_html/*"

  defp local_mail_adapter? do
    Application.get_env(:agentic, Agentic.Mailer)[:adapter] == Swoosh.Adapters.Local
  end
end
