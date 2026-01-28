defmodule Agentic.Knowledge.KnowledgeChunkTest do
  use Agentic.DataCase, async: true

  alias Agentic.Knowledge.KnowledgeChunk

  describe "changeset/2" do
    test "valid changeset with all required fields" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      attrs = %{
        content: "This is chunk content",
        chunk_index: 0,
        knowledge_source_id: source.id
      }

      changeset = KnowledgeChunk.changeset(%KnowledgeChunk{}, attrs)
      assert changeset.valid?
    end

    test "valid changeset with optional metadata" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      attrs = %{
        content: "Chunk content",
        chunk_index: 1,
        knowledge_source_id: source.id,
        metadata: %{"page" => 3}
      }

      changeset = KnowledgeChunk.changeset(%KnowledgeChunk{}, attrs)
      assert changeset.valid?
      assert Ecto.Changeset.get_change(changeset, :metadata) == %{"page" => 3}
    end

    test "invalid changeset when content is missing" do
      attrs = %{chunk_index: 0, knowledge_source_id: Ecto.UUID.generate()}

      changeset = KnowledgeChunk.changeset(%KnowledgeChunk{}, attrs)
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).content
    end

    test "invalid changeset when chunk_index is missing" do
      attrs = %{content: "Content", knowledge_source_id: Ecto.UUID.generate()}

      changeset = KnowledgeChunk.changeset(%KnowledgeChunk{}, attrs)
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).chunk_index
    end

    test "invalid changeset when knowledge_source_id is missing" do
      attrs = %{content: "Content", chunk_index: 0}

      changeset = KnowledgeChunk.changeset(%KnowledgeChunk{}, attrs)
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).knowledge_source_id
    end

    test "invalid changeset when all fields are missing" do
      changeset = KnowledgeChunk.changeset(%KnowledgeChunk{}, %{})
      refute changeset.valid?

      errors = errors_on(changeset)
      assert "can't be blank" in errors.content
      assert "can't be blank" in errors.chunk_index
      assert "can't be blank" in errors.knowledge_source_id
    end
  end

  describe "embedding_changeset/2" do
    test "valid embedding changeset with embedding and provider" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)
      chunk = insert(:knowledge_chunk, knowledge_source: source)

      embedding = Pgvector.new(Enum.map(1..3, fn _ -> :rand.uniform() end))

      changeset =
        KnowledgeChunk.embedding_changeset(chunk, %{
          embedding: embedding,
          embedding_provider: "openai"
        })

      assert changeset.valid?
    end

    test "invalid embedding changeset when embedding is missing" do
      chunk = %KnowledgeChunk{}

      changeset =
        KnowledgeChunk.embedding_changeset(chunk, %{
          embedding_provider: "openai"
        })

      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).embedding
    end

    test "invalid embedding changeset when embedding_provider is missing" do
      chunk = %KnowledgeChunk{}

      embedding = Pgvector.new([0.1, 0.2, 0.3])

      changeset =
        KnowledgeChunk.embedding_changeset(chunk, %{
          embedding: embedding
        })

      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).embedding_provider
    end
  end

  describe "with_embedding/3" do
    test "adds embedding and provider to attrs map" do
      attrs = %{content: "hello", chunk_index: 0}
      embedding = [0.1, 0.2, 0.3]

      result = KnowledgeChunk.with_embedding(attrs, embedding, "openai")

      assert Map.has_key?(result, :embedding)
      assert result.embedding_provider == "openai"
      assert result.content == "hello"
      assert result.chunk_index == 0
    end

    test "returns attrs unchanged when embedding is nil" do
      attrs = %{content: "hello", chunk_index: 0}

      result = KnowledgeChunk.with_embedding(attrs, nil, "openai")

      assert result == attrs
      refute Map.has_key?(result, :embedding)
      refute Map.has_key?(result, :embedding_provider)
    end
  end
end
