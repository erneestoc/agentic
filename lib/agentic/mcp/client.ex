defmodule Agentic.MCP.Client do
  @moduledoc """
  MCP client module using hermes_mcp.

  This module defines the client identity for MCP protocol communication.
  Instances are started dynamically by the ConnectionManager for each MCP server.
  """

  use Hermes.Client,
    name: "Agentic Workflow Platform",
    version: "0.1.0",
    protocol_version: "2025-03-26",
    capabilities: []
end
