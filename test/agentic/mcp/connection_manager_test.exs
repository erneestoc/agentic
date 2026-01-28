defmodule Agentic.MCP.ConnectionManagerTest do
  use Agentic.DataCase, async: false

  alias Agentic.MCP.ConnectionManager

  @moduletag :capture_log

  describe "start_link/1" do
    test "ConnectionManager is running" do
      # ConnectionManager is started by the application supervisor
      assert Process.whereis(ConnectionManager) != nil ||
               GenServer.whereis(ConnectionManager) != nil
    end
  end

  describe "stop_client/1" do
    test "returns {:error, :not_found} for non-existent server" do
      result = ConnectionManager.stop_client("nonexistent-server-id")

      assert result == {:error, :not_found}
    end
  end

  describe "client_running?/1" do
    test "returns false for non-existent server" do
      result = ConnectionManager.client_running?("nonexistent-server-id")

      assert result == false
    end
  end

  describe "get_or_start_client/1 with invalid server" do
    test "returns error when server config has invalid command" do
      # Create a server struct with invalid command that will fail to start
      server = %Agentic.MCP.ServerConfig{
        id: Ecto.UUID.generate(),
        name: "Invalid Server",
        transport_type: "stdio",
        config: %{"command" => "/nonexistent/command/that/does/not/exist", "args" => []},
        status: "inactive",
        organization_id: Ecto.UUID.generate()
      }

      # This should fail because the command doesn't exist
      result = ConnectionManager.get_or_start_client(server)

      # The error could be :enoent (no such file), :timeout, or wrapped error
      assert match?({:error, _}, result)
    end
  end
end
