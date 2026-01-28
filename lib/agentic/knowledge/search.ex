defmodule Agentic.Knowledge.Search do
  @moduledoc """
  Hybrid search engine combining semantic (pgvector) and keyword (tsvector) search
  for knowledge chunks.

  Uses the `knowledge_hybrid_search` PostgreSQL function which implements Reciprocal
  Rank Fusion (RRF) to combine results from both search methods. The function is
  called with a query text (for keyword search) and a query embedding vector (for
  semantic search), returning results ranked by combined RRF score.

  Results are joined with `knowledge_sources` to include source attribution.
  """

  alias Agentic.Repo

  @default_limit 8
  @default_similarity_threshold 0.3
  @default_rrf_k 50
  @default_embeddings_module Agentic.Embeddings.OpenAI

  @doc """
  Performs hybrid search across knowledge chunks using semantic and keyword search.

  Generates a query embedding, then calls the `knowledge_hybrid_search` SQL function
  which combines pgvector cosine similarity and tsvector full-text search using RRF.

  ## Options

    * `:source_ids` - (required) List of knowledge source IDs to search within
    * `:credential_id` - (required) Credential ID for the embedding API
    * `:limit` - Maximum number of results (default: #{@default_limit})
    * `:similarity_threshold` - Minimum cosine similarity for semantic results (default: #{@default_similarity_threshold})
    * `:rrf_k` - RRF constant k (default: #{@default_rrf_k})
    * `:embeddings_module` - Embeddings provider module (default: Agentic.Embeddings.OpenAI)

  ## Returns

    * `{:ok, results}` - List of result maps with keys: chunk_id, content, chunk_index,
      knowledge_source_id, semantic_rank, keyword_rank, rrf_score, source_name
    * `{:error, reason}` - If embedding generation or search fails

  ## Examples

      iex> hybrid_search("machine learning", source_ids: [id], credential_id: cred_id)
      {:ok, [%{"chunk_id" => "...", "content" => "...", "rrf_score" => 0.039, ...}]}

      iex> hybrid_search("query", source_ids: [])
      {:ok, []}

  """
  def hybrid_search(query, opts \\ []) do
    source_ids = Keyword.fetch!(opts, :source_ids)
    credential_id = Keyword.fetch!(opts, :credential_id)
    limit = Keyword.get(opts, :limit, @default_limit)
    similarity_threshold = Keyword.get(opts, :similarity_threshold, @default_similarity_threshold)
    rrf_k = Keyword.get(opts, :rrf_k, @default_rrf_k)
    embeddings_module = Keyword.get(opts, :embeddings_module, @default_embeddings_module)

    if Enum.empty?(source_ids) do
      {:ok, []}
    else
      with {:ok, query_embedding} <- embeddings_module.embed(query, credential_id: credential_id) do
        execute_hybrid_search(
          query,
          query_embedding,
          source_ids,
          limit,
          rrf_k,
          similarity_threshold
        )
      end
    end
  end

  defp execute_hybrid_search(query_text, query_embedding, source_ids, limit, rrf_k, threshold) do
    query_vector = Pgvector.new(query_embedding)
    binary_source_ids = Enum.map(source_ids, &uuid_to_binary!/1)

    sql = """
    SELECT hs.chunk_id, hs.content, hs.chunk_index, hs.knowledge_source_id,
           hs.semantic_rank, hs.keyword_rank, hs.rrf_score,
           ks.name AS source_name
    FROM knowledge_hybrid_search($1::text, $2::vector, $3::uuid[], $4::int, $5::int, $6::float) hs
    JOIN knowledge_sources ks ON ks.id = hs.knowledge_source_id
    ORDER BY hs.rrf_score DESC
    """

    case Repo.query(sql, [query_text, query_vector, binary_source_ids, limit, rrf_k, threshold]) do
      {:ok, %{rows: rows, columns: columns}} ->
        results =
          Enum.map(rows, fn row ->
            columns
            |> Enum.zip(row)
            |> Map.new(fn {col, val} -> {col, cast_column(col, val)} end)
          end)

        {:ok, results}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # Postgrex returns UUIDs as raw 16-byte binaries; convert back to string format
  @uuid_columns ~w(chunk_id knowledge_source_id)
  defp cast_column(column, <<_::128>> = binary) when column in @uuid_columns do
    Ecto.UUID.cast!(binary)
  end

  # Convert Decimal rrf_score to float for easier consumption
  defp cast_column("rrf_score", %Decimal{} = decimal), do: Decimal.to_float(decimal)

  defp cast_column(_column, value), do: value

  defp uuid_to_binary!(uuid_string) do
    {:ok, binary} = Ecto.UUID.dump(uuid_string)
    binary
  end
end
