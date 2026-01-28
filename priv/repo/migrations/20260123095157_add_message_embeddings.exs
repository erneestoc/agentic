defmodule Agentic.Repo.Migrations.AddMessageEmbeddings do
  use Ecto.Migration

  def change do
    alter table(:conversation_messages) do
      # OpenAI text-embedding-3-small dimension
      add :embedding, :vector, size: 1536
      # Track which provider generated embedding
      add :embedding_provider, :string
    end

    # HNSW index for fast cosine similarity search
    create index(
             :conversation_messages,
             ["embedding vector_cosine_ops"],
             using: :hnsw,
             name: :messages_embedding_idx,
             where: "embedding IS NOT NULL"
           )
  end
end
