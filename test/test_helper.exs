Code.require_file("support/mocks.ex", __DIR__)

ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(Agentic.Repo, :manual)
