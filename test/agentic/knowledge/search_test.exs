defmodule Agentic.Knowledge.SearchTest do
  use Agentic.DataCase, async: false

  import Mox

  alias Agentic.Knowledge.Search
  alias Agentic.Knowledge.KnowledgeChunk
  alias Agentic.Repo

  setup :verify_on_exit!

  # Generate a deterministic 1536-dim vector for testing
  defp make_vector(seed) do
    :rand.seed(:exsss, {seed, seed, seed})
    Enum.map(1..1536, fn _ -> :rand.uniform() end)
  end

  defp insert_source_with_chunks(org, opts) do
    source =
      insert(:knowledge_source, organization: org, name: Keyword.get(opts, :name, "Test KB"))

    chunks = Keyword.get(opts, :chunks, [])

    Enum.each(chunks, fn {content, embedding, index} ->
      %KnowledgeChunk{
        content: content,
        chunk_index: index,
        knowledge_source_id: source.id,
        embedding: Pgvector.new(embedding),
        embedding_provider: "openai",
        metadata: %{}
      }
      |> Repo.insert!()
    end)

    source
  end

  describe "hybrid_search/2" do
    setup do
      org = insert(:organization)
      credential = insert(:credential, organization: org)

      # Create vectors: v1 and v2 are similar, v3 is different
      v1 = make_vector(1)
      v2 = make_vector(2)
      v3 = make_vector(42)

      source =
        insert_source_with_chunks(org,
          name: "Machine Learning Guide",
          chunks: [
            {"Machine learning is a subset of artificial intelligence that focuses on building systems that learn from data.",
             v1, 0},
            {"Deep learning uses neural networks with many layers to model complex patterns in data.",
             v2, 1},
            {"The weather forecast for tomorrow predicts sunny skies with a high of 72 degrees.",
             v3, 2}
          ]
        )

      %{
        org: org,
        credential: credential,
        source: source,
        query_vector: v1
      }
    end

    test "returns results ranked by rrf_score descending", %{
      source: source,
      credential: credential,
      query_vector: query_vector
    } do
      Agentic.Embeddings.MockProvider
      |> expect(:embed, fn _text, _opts -> {:ok, query_vector} end)

      assert {:ok, results} =
               Search.hybrid_search("machine learning",
                 source_ids: [source.id],
                 credential_id: credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )

      assert length(results) > 0

      # Results should be sorted by rrf_score descending
      scores = Enum.map(results, fn r -> r["rrf_score"] end)
      assert scores == Enum.sort(scores, :desc)
    end

    test "returns empty results when no sources to search", %{credential: credential} do
      assert {:ok, []} =
               Search.hybrid_search("test query",
                 source_ids: [],
                 credential_id: credential.id
               )
    end

    test "returns empty results when no relevant content exists", %{
      source: source,
      credential: credential
    } do
      # Use a very high similarity threshold so no semantic results match
      # and a nonsense query so no keyword results match either
      # The query vector doesn't matter much since threshold filters everything
      distant_vector = make_vector(999)

      Agentic.Embeddings.MockProvider
      |> expect(:embed, fn _text, _opts -> {:ok, distant_vector} end)

      assert {:ok, results} =
               Search.hybrid_search("xyznonexistent99 qwerty88 zzznotaword",
                 source_ids: [source.id],
                 credential_id: credential.id,
                 similarity_threshold: 0.999,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )

      assert results == []
    end

    test "respects the limit option", %{
      source: source,
      credential: credential,
      query_vector: query_vector
    } do
      Agentic.Embeddings.MockProvider
      |> expect(:embed, fn _text, _opts -> {:ok, query_vector} end)

      assert {:ok, results} =
               Search.hybrid_search("machine learning",
                 source_ids: [source.id],
                 credential_id: credential.id,
                 limit: 1,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )

      assert length(results) <= 1
    end

    test "includes source_name from the parent knowledge_source", %{
      source: source,
      credential: credential,
      query_vector: query_vector
    } do
      Agentic.Embeddings.MockProvider
      |> expect(:embed, fn _text, _opts -> {:ok, query_vector} end)

      assert {:ok, results} =
               Search.hybrid_search("machine learning",
                 source_ids: [source.id],
                 credential_id: credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )

      assert length(results) > 0

      Enum.each(results, fn result ->
        assert result["source_name"] == "Machine Learning Guide"
      end)
    end

    test "filters by knowledge source IDs", %{
      org: org,
      credential: credential,
      query_vector: query_vector
    } do
      other_source =
        insert_source_with_chunks(org,
          name: "Other Document",
          chunks: [
            {"Machine learning overview and introduction to neural networks.", query_vector, 0}
          ]
        )

      Agentic.Embeddings.MockProvider
      |> expect(:embed, fn _text, _opts -> {:ok, query_vector} end)

      # Search only in other_source
      assert {:ok, results} =
               Search.hybrid_search("machine learning",
                 source_ids: [other_source.id],
                 credential_id: credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )

      # All results should be from other_source
      Enum.each(results, fn result ->
        assert result["knowledge_source_id"] == other_source.id
      end)
    end

    test "returns error when embedding call fails", %{
      source: source,
      credential: credential
    } do
      Agentic.Embeddings.MockProvider
      |> expect(:embed, fn _text, _opts -> {:error, {:api_error, 500, "Internal error"}} end)

      assert {:error, _reason} =
               Search.hybrid_search("test query",
                 source_ids: [source.id],
                 credential_id: credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )
    end

    test "result maps include expected keys", %{
      source: source,
      credential: credential,
      query_vector: query_vector
    } do
      Agentic.Embeddings.MockProvider
      |> expect(:embed, fn _text, _opts -> {:ok, query_vector} end)

      assert {:ok, [result | _]} =
               Search.hybrid_search("machine learning",
                 source_ids: [source.id],
                 credential_id: credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )

      expected_keys =
        ~w(chunk_id content chunk_index knowledge_source_id semantic_rank keyword_rank rrf_score source_name)

      Enum.each(expected_keys, fn key ->
        assert Map.has_key?(result, key), "Expected result to have key #{inspect(key)}"
      end)
    end
  end
end
