defmodule Agentic.MCP.ConnectionManager do
  @moduledoc """
  Manages MCP client process lifecycle using DynamicSupervisor.

  Starts/stops client processes per MCP server configuration.
  Each client is registered in Agentic.MCP.ClientRegistry for lookup by server ID.
  """

  use DynamicSupervisor

  require Logger

  alias Agentic.MCP.{Client, ServerConfig}

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end

  @doc """
  Starts a client process for the given MCP server config.
  Returns {:ok, pid} or {:error, reason}.
  """
  @spec start_client(ServerConfig.t()) :: {:ok, pid()} | {:error, term()}
  def start_client(%ServerConfig{} = server) do
    child_spec = build_child_spec(server)
    DynamicSupervisor.start_child(__MODULE__, child_spec)
  end

  @doc """
  Stops a client process by server ID.
  """
  @spec stop_client(String.t()) :: :ok | {:error, :not_found}
  def stop_client(server_id) do
    case Registry.lookup(Agentic.MCP.ClientRegistry, server_id) do
      [{pid, _}] ->
        DynamicSupervisor.terminate_child(__MODULE__, pid)

      [] ->
        {:error, :not_found}
    end
  end

  @doc """
  Gets the client PID for a server, starting it if needed.
  """
  @spec get_or_start_client(ServerConfig.t()) :: {:ok, pid()} | {:error, term()}
  def get_or_start_client(%ServerConfig{} = server) do
    case Registry.lookup(Agentic.MCP.ClientRegistry, server.id) do
      [{pid, _}] -> {:ok, pid}
      [] -> start_client(server)
    end
  end

  @doc """
  Checks if a client is currently running for the given server ID.
  """
  @spec client_running?(String.t()) :: boolean()
  def client_running?(server_id) do
    case Registry.lookup(Agentic.MCP.ClientRegistry, server_id) do
      [{_pid, _}] -> true
      [] -> false
    end
  end

  # Build child spec for a stdio transport server
  defp build_child_spec(%{transport_type: "stdio"} = server) do
    %{
      id: server.id,
      start:
        {Client, :start_link,
         [
           [
             name: via_tuple(server.id),
             transport_name: via_tuple("#{server.id}:transport"),
             transport:
               {:stdio,
                [
                  command: server.config["command"],
                  args: server.config["args"] || [],
                  env: build_env(server.config["env"])
                ]}
           ]
         ]},
      restart: :temporary
    }
  end

  # Build child spec for an HTTP transport server
  defp build_child_spec(%{transport_type: "http"} = server) do
    headers = build_headers(server)

    %{
      id: server.id,
      start:
        {Client, :start_link,
         [
           [
             name: via_tuple(server.id),
             transport_name: via_tuple("#{server.id}:transport"),
             transport:
               {:streamable_http,
                [
                  base_url: server.config["url"],
                  headers: headers
                ]}
           ]
         ]},
      restart: :temporary
    }
  end

  defp via_tuple(key) do
    {:via, Registry, {Agentic.MCP.ClientRegistry, key}}
  end

  defp build_env(nil), do: []
  defp build_env(env) when is_map(env), do: Enum.map(env, fn {k, v} -> {k, v} end)

  defp build_headers(%{auth_token: nil} = server) do
    server.config["headers"] || []
  end

  defp build_headers(%{auth_token: token} = server) do
    base_headers = server.config["headers"] || []
    [{"Authorization", "Bearer #{token}"} | base_headers]
  end
end
