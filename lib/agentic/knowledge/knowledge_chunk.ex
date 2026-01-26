defmodule Agentic.Knowledge.KnowledgeChunk do
  @moduledoc """
  Schema for knowledge chunks - embedded segments of a knowledge source document.

  A chunk represents a portion of a knowledge source document that has been split
  for embedding. Each chunk contains the text content and optionally its vector
  embedding for semantic search.

  Chunks are ordered by chunk_index within their parent knowledge source.

  ## Database columns not in Ecto schema

  - `search_vector` (tsvector) - A PostgreSQL `GENERATED ALWAYS AS` column that
    automatically computes `to_tsvector('english', coalesce(content, ''))` from the
    content field. This column is indexed with a GIN index and used by the
    `knowledge_hybrid_search` SQL function for full-text keyword search. Ecto does
    not need to read or write this column; it is managed entirely by PostgreSQL.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "knowledge_chunks" do
    field :content, :string
    field :chunk_index, :integer
    field :embedding, Pgvector.Ecto.Vector
    field :embedding_provider, :string
    field :metadata, :map, default: %{}

    belongs_to :knowledge_source, Agentic.Knowledge.KnowledgeSource

    timestamps(type: :utc_datetime)
  end

  @doc """
  Changeset for creating a knowledge chunk.
  """
  def changeset(chunk, attrs) do
    chunk
    |> cast(attrs, [
      :content,
      :chunk_index,
      :metadata,
      :knowledge_source_id
    ])
    |> validate_required([:content, :chunk_index, :knowledge_source_id])
    |> foreign_key_constraint(:knowledge_source_id)
  end

  @doc """
  Changeset for updating a chunk's embedding.
  """
  def embedding_changeset(chunk, attrs) do
    chunk
    |> cast(attrs, [:embedding, :embedding_provider])
    |> validate_required([:embedding, :embedding_provider])
  end

  @doc """
  Adds an embedding to a chunk attrs map.

  ## Examples

      iex> attrs = %{content: "hello", chunk_index: 0}
      iex> KnowledgeChunk.with_embedding(attrs, [0.1, 0.2, 0.3], "openai")
      %{content: "hello", chunk_index: 0, embedding: %Pgvector{...}, embedding_provider: "openai"}

      iex> attrs = %{content: "hello", chunk_index: 0}
      iex> KnowledgeChunk.with_embedding(attrs, nil, "openai")
      %{content: "hello", chunk_index: 0}
  """
  def with_embedding(attrs, embedding, provider) when is_list(embedding) do
    attrs
    |> Map.put(:embedding, Pgvector.new(embedding))
    |> Map.put(:embedding_provider, provider)
  end

  def with_embedding(attrs, nil, _provider), do: attrs
end
