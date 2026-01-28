defmodule Agentic.Embeddings.OpenAITest do
  use Agentic.DataCase, async: true

  alias Agentic.Embeddings.OpenAI

  @moduletag :capture_log

  describe "dimension/0" do
    test "returns 1536 for text-embedding-3-small" do
      assert OpenAI.dimension() == 1536
    end
  end

  describe "embed/2" do
    setup do
      bypass = Bypass.open()

      Application.put_env(:agentic, Agentic.Embeddings.OpenAI,
        base_url: "http://localhost:#{bypass.port}/v1"
      )

      on_exit(fn ->
        Application.delete_env(:agentic, Agentic.Embeddings.OpenAI)
      end)

      org = insert(:organization)
      credential = insert(:credential, organization: org)

      %{bypass: bypass, credential: credential}
    end

    test "returns {:ok, vector} on successful API response", %{
      bypass: bypass,
      credential: credential
    } do
      embedding = Enum.map(1..1536, fn i -> i / 1536 end)

      Bypass.expect_once(bypass, "POST", "/v1/embeddings", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)
        assert decoded["model"] == "text-embedding-3-small"
        assert decoded["input"] == ["hello world"]

        response = %{
          "data" => [%{"index" => 0, "embedding" => embedding}],
          "model" => "text-embedding-3-small",
          "usage" => %{"prompt_tokens" => 2, "total_tokens" => 2}
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      assert {:ok, result} = OpenAI.embed("hello world", credential_id: credential.id)
      assert is_list(result)
      assert length(result) == 1536
    end

    test "returns {:error, {:api_error, status, body}} on API error", %{
      bypass: bypass,
      credential: credential
    } do
      Bypass.expect_once(bypass, "POST", "/v1/embeddings", fn conn ->
        error_body = %{
          "error" => %{
            "message" => "Rate limit exceeded",
            "type" => "rate_limit_error",
            "code" => "rate_limit_exceeded"
          }
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(429, Jason.encode!(error_body))
      end)

      assert {:error, {:api_error, 429, _body}} =
               OpenAI.embed("hello world", credential_id: credential.id)
    end

    test "returns {:error, {:request_failed, reason}} on network error", %{
      bypass: bypass,
      credential: credential
    } do
      Bypass.down(bypass)

      assert {:error, {:request_failed, _reason}} =
               OpenAI.embed("hello world", credential_id: credential.id)
    end

    test "raises when credential_id is missing" do
      assert_raise KeyError, ~r/key :credential_id not found/, fn ->
        OpenAI.embed("hello world", [])
      end
    end

    test "raises when credential does not exist", %{bypass: _bypass} do
      fake_id = Ecto.UUID.generate()

      assert_raise Ecto.NoResultsError, fn ->
        OpenAI.embed("hello world", credential_id: fake_id)
      end
    end
  end

  describe "embed_batch/2" do
    setup do
      bypass = Bypass.open()

      Application.put_env(:agentic, Agentic.Embeddings.OpenAI,
        base_url: "http://localhost:#{bypass.port}/v1"
      )

      on_exit(fn ->
        Application.delete_env(:agentic, Agentic.Embeddings.OpenAI)
      end)

      org = insert(:organization)
      credential = insert(:credential, organization: org)

      %{bypass: bypass, credential: credential}
    end

    test "returns {:ok, [vectors]} on successful batch response", %{
      bypass: bypass,
      credential: credential
    } do
      embedding_1 = Enum.map(1..1536, fn i -> i / 1536 end)
      embedding_2 = Enum.map(1..1536, fn i -> (1536 - i) / 1536 end)

      Bypass.expect_once(bypass, "POST", "/v1/embeddings", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)
        assert decoded["input"] == ["first text", "second text"]

        response = %{
          "data" => [
            %{"index" => 0, "embedding" => embedding_1},
            %{"index" => 1, "embedding" => embedding_2}
          ],
          "model" => "text-embedding-3-small",
          "usage" => %{"prompt_tokens" => 4, "total_tokens" => 4}
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      assert {:ok, [vec1, vec2]} =
               OpenAI.embed_batch(["first text", "second text"], credential_id: credential.id)

      assert length(vec1) == 1536
      assert length(vec2) == 1536
    end

    test "returns embeddings sorted by index regardless of response order", %{
      bypass: bypass,
      credential: credential
    } do
      embedding_1 = List.duplicate(0.1, 1536)
      embedding_2 = List.duplicate(0.2, 1536)

      Bypass.expect_once(bypass, "POST", "/v1/embeddings", fn conn ->
        # Return embeddings out of order
        response = %{
          "data" => [
            %{"index" => 1, "embedding" => embedding_2},
            %{"index" => 0, "embedding" => embedding_1}
          ]
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      assert {:ok, [vec1, vec2]} =
               OpenAI.embed_batch(["first", "second"], credential_id: credential.id)

      # vec1 should be embedding_1 (index 0), vec2 should be embedding_2 (index 1)
      assert hd(vec1) == 0.1
      assert hd(vec2) == 0.2
    end

    test "returns error on 500 server error", %{
      bypass: bypass,
      credential: credential
    } do
      Bypass.expect_once(bypass, "POST", "/v1/embeddings", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(500, Jason.encode!(%{"error" => "Internal server error"}))
      end)

      assert {:error, {:api_error, 500, _body}} =
               OpenAI.embed_batch(["text"], credential_id: credential.id)
    end

    test "sends correct authorization header", %{
      bypass: bypass,
      credential: credential
    } do
      Bypass.expect_once(bypass, "POST", "/v1/embeddings", fn conn ->
        auth_header =
          Enum.find_value(conn.req_headers, fn
            {"authorization", value} -> value
            _ -> nil
          end)

        assert auth_header == "Bearer sk-test-key-123"

        response = %{
          "data" => [%{"index" => 0, "embedding" => List.duplicate(0.0, 1536)}]
        }

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(response))
      end)

      assert {:ok, _} = OpenAI.embed_batch(["text"], credential_id: credential.id)
    end
  end
end
