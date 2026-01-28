defmodule Agentic.Repo.Migrations.CreateKnowledgeTables do
  use Ecto.Migration

  def change do
    create table(:knowledge_sources, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :file_name, :string, null: false
      add :file_type, :string, null: false
      add :file_size, :integer
      add :status, :string, default: "uploading", null: false
      add :chunk_count, :integer, default: 0
      add :error_message, :text
      add :sanitization_log, :jsonb, default: "[]"

      add :organization_id, references(:organizations, type: :binary_id, on_delete: :delete_all),
        null: false

      timestamps(type: :utc_datetime)
    end

    create index(:knowledge_sources, [:organization_id])
    create index(:knowledge_sources, [:status])

    create table(:knowledge_chunks, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :content, :text, null: false
      add :chunk_index, :integer, null: false
      add :embedding, :vector, size: 1536
      add :embedding_provider, :string
      add :metadata, :jsonb, default: "{}"

      add :knowledge_source_id,
          references(:knowledge_sources, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:knowledge_chunks, [:knowledge_source_id])

    # HNSW index for fast cosine similarity search on knowledge chunks
    create index(
             :knowledge_chunks,
             ["embedding vector_cosine_ops"],
             using: :hnsw,
             name: :knowledge_chunks_embedding_idx,
             where: "embedding IS NOT NULL"
           )
  end
end
