defmodule Agentic.MCP.ClientTest do
  @moduledoc """
  Tests for MCP Client module.

  Note: The Client module uses Hermes.Client macro which requires actual transport.
  These tests focus on module structure and error scenarios.
  """
  use ExUnit.Case, async: true

  alias Agentic.MCP.Client

  describe "module structure" do
    test "module exists and is loadable" do
      assert Code.ensure_loaded?(Client)
    end

    test "exports expected functions via Hermes.Client macro" do
      # Ensure module is fully loaded before checking exports
      {:module, _} = Code.ensure_loaded(Client)

      # Hermes.Client provides these via __using__ macro
      # child_spec is used by start_link
      assert Client.__info__(:functions) |> Keyword.has_key?(:child_spec)
    end

    test "has list_tools function" do
      {:module, _} = Code.ensure_loaded(Client)
      assert Client.__info__(:functions) |> Keyword.has_key?(:list_tools)
    end
  end

  describe "start_link/1 with invalid options" do
    test "fails with empty options" do
      # Hermes.Client expects transport option - the supervisor process
      # crashes with KeyError when transport is missing
      Process.flag(:trap_exit, true)

      result =
        try do
          Client.start_link([])
        catch
          :exit, reason -> {:error, reason}
        end

      # The error is a KeyError for :transport key
      case result do
        {:error, {%KeyError{key: :transport}, _}} -> :ok
        {:error, other} -> assert match?({%KeyError{key: :transport}, _}, other)
      end
    end

    test "fails without transport option" do
      Process.flag(:trap_exit, true)

      result =
        try do
          Client.start_link(name: :test_client)
        catch
          :exit, reason -> {:error, reason}
        end

      case result do
        {:error, {%KeyError{key: :transport}, _}} -> :ok
        {:error, other} -> assert match?({%KeyError{key: :transport}, _}, other)
      end
    end
  end
end
