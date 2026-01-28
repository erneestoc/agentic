defmodule Agentic.MCPTest do
  use Agentic.DataCase, async: true

  import Agentic.Factory

  alias Agentic.MCP

  setup do
    org = insert(:organization)
    %{org: org}
  end

  defp valid_stdio_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        name: "Test MCP Server",
        transport_type: "stdio",
        config: %{"command" => "/usr/bin/mcp-server", "args" => ["--mode", "dev"]}
      },
      overrides
    )
  end

  defp valid_http_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        name: "HTTP MCP Server",
        transport_type: "http",
        config: %{"url" => "http://localhost:8080"}
      },
      overrides
    )
  end

  defp create_server(org, attrs \\ %{}) do
    {:ok, server} = MCP.create_server_without_validation(org, valid_stdio_attrs(attrs))
    server
  end

  ## list_servers/2

  describe "list_servers/2" do
    test "returns servers for an organization", %{org: org} do
      server = create_server(org)
      other_org = insert(:organization)
      _other = create_server(other_org, %{name: "Other Server"})

      result = MCP.list_servers(org)

      assert length(result) == 1
      assert hd(result).id == server.id
    end

    test "returns empty list when org has no servers", %{org: org} do
      assert MCP.list_servers(org) == []
    end

    test "default filters to org-level servers (no workflow_id)", %{org: org} do
      _org_level = create_server(org, %{name: "Org Level"})
      workflow = insert(:workflow, organization: org)

      {:ok, _wf_level} =
        MCP.create_server_without_validation(
          org,
          valid_stdio_attrs(%{
            name: "WF Level",
            workflow_id: workflow.id
          })
        )

      result = MCP.list_servers(org)

      assert length(result) == 1
      assert hd(result).name == "Org Level"
    end

    test "with workflow_id: :all returns all servers", %{org: org} do
      create_server(org, %{name: "Org Level"})
      workflow = insert(:workflow, organization: org)

      {:ok, _wf_level} =
        MCP.create_server_without_validation(
          org,
          valid_stdio_attrs(%{
            name: "WF Level",
            workflow_id: workflow.id
          })
        )

      result = MCP.list_servers(org, workflow_id: :all)

      assert length(result) == 2
    end

    test "with specific workflow_id returns org-level plus workflow-specific", %{org: org} do
      _org_level = create_server(org, %{name: "Org Level"})
      workflow = insert(:workflow, organization: org)

      {:ok, _wf_level} =
        MCP.create_server_without_validation(
          org,
          valid_stdio_attrs(%{
            name: "WF Level",
            workflow_id: workflow.id
          })
        )

      result = MCP.list_servers(org, workflow_id: workflow.id)

      assert length(result) == 2
    end
  end

  ## get_server!/1

  describe "get_server!/1" do
    test "returns server by id", %{org: org} do
      server = create_server(org)

      result = MCP.get_server!(server.id)

      assert result.id == server.id
      assert result.name == server.name
    end

    test "raises on missing id" do
      assert_raise Ecto.NoResultsError, fn ->
        MCP.get_server!(Ecto.UUID.generate())
      end
    end
  end

  ## get_server_for_org!/2

  describe "get_server_for_org!/2" do
    test "returns server scoped to org", %{org: org} do
      server = create_server(org)

      result = MCP.get_server_for_org!(org, server.id)

      assert result.id == server.id
    end

    test "raises when server belongs to different org", %{org: org} do
      other_org = insert(:organization)
      server = create_server(other_org, %{name: "Other Org Server"})

      assert_raise Ecto.NoResultsError, fn ->
        MCP.get_server_for_org!(org, server.id)
      end
    end
  end

  ## create_server_without_validation/2

  describe "create_server_without_validation/2" do
    test "creates stdio server with valid attrs", %{org: org} do
      attrs = valid_stdio_attrs()

      assert {:ok, server} = MCP.create_server_without_validation(org, attrs)

      assert server.name == "Test MCP Server"
      assert server.transport_type == "stdio"
      assert server.config["command"] == "/usr/bin/mcp-server"
      assert server.status == "inactive"
      assert server.organization_id == org.id
    end

    test "creates http server with valid attrs", %{org: org} do
      attrs = valid_http_attrs()

      assert {:ok, server} = MCP.create_server_without_validation(org, attrs)

      assert server.name == "HTTP MCP Server"
      assert server.transport_type == "http"
      assert server.config["url"] == "http://localhost:8080"
    end

    test "returns error with missing required fields", %{org: org} do
      assert {:error, changeset} = MCP.create_server_without_validation(org, %{})

      assert %{name: ["can't be blank"], transport_type: ["can't be blank"]} =
               errors_on(changeset)
    end

    test "returns error with invalid transport_type", %{org: org} do
      attrs = %{name: "Bad Transport", transport_type: "websocket"}

      assert {:error, changeset} = MCP.create_server_without_validation(org, attrs)

      assert %{transport_type: ["is invalid"]} = errors_on(changeset)
    end

    test "returns error when stdio server missing command in config", %{org: org} do
      attrs = %{name: "No Command", transport_type: "stdio", config: %{}}

      assert {:error, changeset} = MCP.create_server_without_validation(org, attrs)

      assert %{config: ["stdio transport requires 'command' in config"]} =
               errors_on(changeset)
    end

    test "returns error when http server missing url in config", %{org: org} do
      attrs = %{name: "No URL", transport_type: "http", config: %{}}

      assert {:error, changeset} = MCP.create_server_without_validation(org, attrs)

      assert %{config: ["http transport requires 'url' in config"]} =
               errors_on(changeset)
    end

    test "creates server with auth_token", %{org: org} do
      attrs = valid_http_attrs(%{name: "Auth Server", auth_token: "secret-token"})

      assert {:ok, server} = MCP.create_server_without_validation(org, attrs)

      assert server.auth_token == "secret-token"
    end

    test "creates server scoped to workflow", %{org: org} do
      workflow = insert(:workflow, organization: org)
      attrs = valid_stdio_attrs(%{name: "WF Server", workflow_id: workflow.id})

      assert {:ok, server} = MCP.create_server_without_validation(org, attrs)

      assert server.workflow_id == workflow.id
    end

    test "enforces unique name per organization", %{org: org} do
      create_server(org, %{name: "Unique Server"})

      assert {:error, changeset} =
               MCP.create_server_without_validation(
                 org,
                 valid_stdio_attrs(%{name: "Unique Server"})
               )

      assert %{organization_id: ["server name already exists in this organization"]} =
               errors_on(changeset)
    end
  end

  ## update_server/2 (without connectivity -- uses create_server_without_validation for setup)

  describe "update_server/2" do
    test "updates server name", %{org: org} do
      server = create_server(org)

      # Updating name only (no transport changes) skips connectivity validation
      assert {:ok, updated} = MCP.update_server(server, %{name: "Updated Name"})

      assert updated.name == "Updated Name"
    end

    test "updates server status", %{org: org} do
      server = create_server(org)

      assert {:ok, updated} = MCP.update_server(server, %{status: "active"})

      assert updated.status == "active"
    end
  end

  ## delete_server/1

  describe "delete_server/1" do
    test "deletes server", %{org: org} do
      server = create_server(org)

      assert {:ok, _deleted} = MCP.delete_server(server)

      assert_raise Ecto.NoResultsError, fn ->
        MCP.get_server!(server.id)
      end
    end
  end

  ## change_server/2

  describe "change_server/2" do
    test "returns changeset", %{org: org} do
      server = create_server(org)

      assert %Ecto.Changeset{} = MCP.change_server(server)
    end

    test "returns changeset with attrs", %{org: org} do
      server = create_server(org)

      changeset = MCP.change_server(server, %{name: "Changed"})

      assert changeset.changes.name == "Changed"
    end
  end
end
