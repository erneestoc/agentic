defmodule Agentic.Executions.NodeProcessors.HTTPRequestTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.HTTPRequest

  # Helper to build a Node struct with given config
  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "http_request",
      name: "Test HTTP Request",
      config: config
    }
  end

  describe "execute/2 with Bypass GET requests" do
    test "successful GET returns response and status" do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "GET", "/api/data", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"result" => "success"}))
      end)

      node =
        build_node(%{
          "url" => "http://localhost:#{bypass.port}/api/data",
          "method" => "GET"
        })

      assert {:ok, %{response: %{"result" => "success"}, status: 200}} =
               HTTPRequest.execute(node, %{})
    end

    test "GET with URL template variable resolution" do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "GET", "/api/users/42", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 42, "name" => "Alice"}))
      end)

      node =
        build_node(%{
          "url" => "http://localhost:#{bypass.port}/api/users/{{user_id}}",
          "method" => "GET"
        })

      assert {:ok, %{response: %{"id" => 42, "name" => "Alice"}, status: 200}} =
               HTTPRequest.execute(node, %{"user_id" => "42"})
    end

    test "GET with nested dot notation template variables" do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "GET", "/api/items/abc", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"found" => true}))
      end)

      node =
        build_node(%{
          "url" => "http://localhost:#{bypass.port}/api/items/{{order.item_id}}",
          "method" => "GET"
        })

      context = %{"order" => %{"item_id" => "abc"}}

      assert {:ok, %{response: %{"found" => true}, status: 200}} =
               HTTPRequest.execute(node, context)
    end
  end

  describe "execute/2 with Bypass POST requests" do
    test "successful POST with JSON body" do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "POST", "/api/create", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(201, Jason.encode!(%{"id" => "new-1", "created" => true}))
      end)

      node =
        build_node(%{
          "url" => "http://localhost:#{bypass.port}/api/create",
          "method" => "POST",
          "body" => Jason.encode!(%{"name" => "Widget", "price" => 9.99})
        })

      assert {:ok, %{response: %{"id" => "new-1", "created" => true}, status: 201}} =
               HTTPRequest.execute(node, %{})
    end

    test "POST with template variables in body" do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "POST", "/api/submit", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"submitted" => true}))
      end)

      node =
        build_node(%{
          "url" => "http://localhost:#{bypass.port}/api/submit",
          "method" => "POST",
          "body" => ~s({"name": "{{customer_name}}", "email": "{{customer_email}}"})
        })

      context = %{
        "customer_name" => "Alice",
        "customer_email" => "alice@example.com"
      }

      assert {:ok, %{response: %{"submitted" => true}, status: 200}} =
               HTTPRequest.execute(node, context)
    end
  end

  describe "execute/2 HTTP error responses" do
    test "4xx response returns error with status and body" do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "GET", "/api/notfound", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(404, Jason.encode!(%{"error" => "not found"}))
      end)

      node =
        build_node(%{
          "url" => "http://localhost:#{bypass.port}/api/notfound",
          "method" => "GET"
        })

      assert {:error, %{status: 404, body: %{"error" => "not found"}}} =
               HTTPRequest.execute(node, %{})
    end

    test "5xx response returns error with status and body" do
      bypass = Bypass.open()

      # Req retries on 500 by default, so expect multiple calls
      Bypass.expect(bypass, "GET", "/api/error", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(500, Jason.encode!(%{"error" => "internal server error"}))
      end)

      node =
        build_node(%{
          "url" => "http://localhost:#{bypass.port}/api/error",
          "method" => "GET"
        })

      assert {:error, %{status: 500, body: %{"error" => "internal server error"}}} =
               HTTPRequest.execute(node, %{})
    end

    test "connection error returns error tuple" do
      # Use a port that is not listening
      node =
        build_node(%{
          "url" => "http://localhost:1/api/unreachable",
          "method" => "GET"
        })

      assert {:error, %Req.TransportError{}} = HTTPRequest.execute(node, %{})
    end
  end

  describe "execute/2 default values" do
    test "defaults to GET method when method not specified" do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "GET", "/api/default", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"ok" => true}))
      end)

      node =
        build_node(%{
          "url" => "http://localhost:#{bypass.port}/api/default"
        })

      assert {:ok, %{response: %{"ok" => true}, status: 200}} =
               HTTPRequest.execute(node, %{})
    end

    test "raises on empty URL" do
      node = build_node(%{"url" => "", "method" => "GET"})

      # Empty URL raises ArgumentError from Finch (no scheme)
      assert_raise ArgumentError, fn ->
        HTTPRequest.execute(node, %{})
      end
    end
  end

  describe "execute/2 headers" do
    test "passes custom headers with template resolution" do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "GET", "/api/auth", fn conn ->
        auth_header =
          Enum.find_value(conn.req_headers, fn
            {"authorization", value} -> value
            _ -> nil
          end)

        if auth_header == "Bearer my-token-123" do
          conn
          |> Plug.Conn.put_resp_content_type("application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"authenticated" => true}))
        else
          conn
          |> Plug.Conn.resp(401, Jason.encode!(%{"error" => "unauthorized"}))
        end
      end)

      node =
        build_node(%{
          "url" => "http://localhost:#{bypass.port}/api/auth",
          "method" => "GET",
          "headers" => %{"authorization" => "Bearer {{token}}"}
        })

      assert {:ok, %{response: %{"authenticated" => true}, status: 200}} =
               HTTPRequest.execute(node, %{"token" => "my-token-123"})
    end
  end

  describe "execute/2 config key formats" do
    test "accepts atom keys in config" do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "GET", "/api/atoms", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"ok" => true}))
      end)

      node =
        build_node(%{
          url: "http://localhost:#{bypass.port}/api/atoms",
          method: "GET"
        })

      assert {:ok, %{response: %{"ok" => true}, status: 200}} =
               HTTPRequest.execute(node, %{})
    end
  end
end
