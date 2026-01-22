defmodule Agentic.Repo do
  use Ecto.Repo,
    otp_app: :agentic,
    adapter: Ecto.Adapters.Postgres
end
