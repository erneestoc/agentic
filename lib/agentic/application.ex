defmodule Agentic.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      AgenticWeb.Telemetry,
      Agentic.Repo,
      {DNSCluster, query: Application.get_env(:agentic, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Agentic.PubSub},
      # Oban for background job processing
      {Oban, Application.fetch_env!(:agentic, Oban)},
      # Registry for conversation servers
      {Registry, keys: :unique, name: Agentic.ConversationRegistry},
      # Dynamic supervisor for conversation servers
      {DynamicSupervisor, strategy: :one_for_one, name: Agentic.ConversationSupervisor},
      # Registry for MCP client processes
      {Registry, keys: :unique, name: Agentic.MCP.ClientRegistry},
      # Dynamic supervisor for MCP client processes
      Agentic.MCP.ConnectionManager,
      # Start to serve requests, typically the last entry
      AgenticWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Agentic.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    AgenticWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
