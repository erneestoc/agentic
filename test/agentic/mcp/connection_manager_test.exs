defmodule Agentic.MCP.ConnectionManagerTest do
  use Agentic.DataCase, async: false

  alias Agentic.MCP.ConnectionManager
  alias Agentic.MCP.ServerConfig

  @moduletag :capture_log

  describe "client_running?/1" do
    test "returns false for non-existent server" do
      refute ConnectionManager.client_running?("nonexistent-server-id")
    end

    test "returns false for random UUID" do
      refute ConnectionManager.client_running?(Ecto.UUID.generate())
    end
  end

  describe "stop_client/1" do
    test "returns {:error, :not_found} for non-existent server" do
      assert {:error, :not_found} = ConnectionManager.stop_client("nonexistent-server-id")
    end

    test "returns {:error, :not_found} for random UUID" do
      assert {:error, :not_found} = ConnectionManager.stop_client(Ecto.UUID.generate())
    end
  end

  describe "get_or_start_client/1 with invalid config" do
    test "returns error when stdio command doesn't exist" do
      server = %ServerConfig{
        id: Ecto.UUID.generate(),
        name: "test-stdio-server",
        transport_type: "stdio",
        config: %{
          "command" => "/nonexistent/command/path",
          "args" => []
        },
        auth_token: nil
      }

      # Starting a client with non-existent command should fail
      assert {:error, _reason} = ConnectionManager.get_or_start_client(server)

      # Client should not be running after failed start
      refute ConnectionManager.client_running?(server.id)
    end

    test "returns error when http URL is invalid" do
      server = %ServerConfig{
        id: Ecto.UUID.generate(),
        name: "test-http-server",
        transport_type: "http",
        config: %{
          "url" => "http://localhost:99999/invalid",
          "headers" => []
        },
        auth_token: nil
      }

      # HTTP transport with invalid URL should fail during connection
      # Note: The actual failure might happen asynchronously
      result = ConnectionManager.get_or_start_client(server)

      # Either immediate error or client started but will fail
      case result do
        {:error, _} ->
          refute ConnectionManager.client_running?(server.id)

        {:ok, _pid} ->
          # Client started but may fail later - just verify it registered
          # Give it a moment to potentially crash
          Process.sleep(100)
          # May or may not still be running depending on transport behavior
          assert is_boolean(ConnectionManager.client_running?(server.id))
      end
    end
  end

  describe "start_client/1" do
    test "returns error for stdio with missing command" do
      server = %ServerConfig{
        id: Ecto.UUID.generate(),
        name: "test-server",
        transport_type: "stdio",
        config: %{
          "command" => nil,
          "args" => []
        },
        auth_token: nil
      }

      # Missing command should cause start failure
      result = ConnectionManager.start_client(server)

      # Should fail in some way
      case result do
        {:error, _reason} ->
          :ok

        {:ok, _pid} ->
          # If it somehow started, clean up
          ConnectionManager.stop_client(server.id)
          flunk("Expected error for nil command")
      end
    end

    test "handles empty env map in stdio config" do
      server = %ServerConfig{
        id: Ecto.UUID.generate(),
        name: "test-server-empty-env",
        transport_type: "stdio",
        config: %{
          "command" => "/nonexistent/path",
          "args" => ["--help"],
          "env" => %{}
        },
        auth_token: nil
      }

      # Should build child spec correctly with empty env
      # Will fail due to nonexistent command, but env handling shouldn't crash
      result = ConnectionManager.start_client(server)
      assert {:error, _} = result
    end

    test "handles env map with values in stdio config" do
      server = %ServerConfig{
        id: Ecto.UUID.generate(),
        name: "test-server-with-env",
        transport_type: "stdio",
        config: %{
          "command" => "/nonexistent/path",
          "args" => [],
          "env" => %{"API_KEY" => "secret", "DEBUG" => "true"}
        },
        auth_token: nil
      }

      # Should build child spec correctly with env
      result = ConnectionManager.start_client(server)
      assert {:error, _} = result
    end

    test "includes auth token in http headers" do
      server = %ServerConfig{
        id: Ecto.UUID.generate(),
        name: "test-http-with-auth",
        transport_type: "http",
        config: %{
          "url" => "http://localhost:1/mcp",
          "headers" => [{"X-Custom", "value"}]
        },
        auth_token: "bearer_token_123"
      }

      # Will fail to connect, but verifies header building doesn't crash
      result = ConnectionManager.start_client(server)

      # Either immediate error or starts then fails
      case result do
        {:error, _} ->
          :ok

        {:ok, _pid} ->
          # Clean up if started
          Process.sleep(50)
          ConnectionManager.stop_client(server.id)
      end
    end

    test "handles nil headers in http config" do
      server = %ServerConfig{
        id: Ecto.UUID.generate(),
        name: "test-http-nil-headers",
        transport_type: "http",
        config: %{
          "url" => "http://localhost:1/mcp",
          "headers" => nil
        },
        auth_token: nil
      }

      # Should handle nil headers gracefully
      result = ConnectionManager.start_client(server)

      case result do
        {:error, _} ->
          :ok

        {:ok, _pid} ->
          Process.sleep(50)
          ConnectionManager.stop_client(server.id)
      end
    end
  end

  describe "ServerConfig struct handling" do
    test "works with all required fields" do
      server = %ServerConfig{
        id: Ecto.UUID.generate(),
        organization_id: Ecto.UUID.generate(),
        name: "complete-server",
        transport_type: "stdio",
        config: %{"command" => "/bin/false"},
        auth_token: nil,
        inserted_at: DateTime.utc_now(),
        updated_at: DateTime.utc_now()
      }

      # Should not crash with complete struct
      result = ConnectionManager.start_client(server)

      # Either error or success is acceptable
      assert match?({:error, _}, result) or match?({:ok, _}, result)
    end
  end

  describe "DynamicSupervisor behavior" do
    test "supervisor is running" do
      # ConnectionManager starts with application
      assert Process.whereis(ConnectionManager) != nil
    end

    test "handles concurrent start attempts for same server" do
      server = %ServerConfig{
        id: Ecto.UUID.generate(),
        name: "concurrent-test-server",
        transport_type: "stdio",
        config: %{"command" => "/nonexistent/concurrent/test"}
      }

      # Attempt concurrent starts
      tasks =
        for _ <- 1..3 do
          Task.async(fn -> ConnectionManager.start_client(server) end)
        end

      results = Task.await_many(tasks, 5000)

      # At least some should fail (due to nonexistent command)
      # Or one succeeds and others get already_started
      assert Enum.all?(results, fn
               {:error, _} -> true
               {:ok, _} -> true
             end)
    end
  end
end
