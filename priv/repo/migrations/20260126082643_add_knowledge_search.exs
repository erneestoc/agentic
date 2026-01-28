defmodule Agentic.Repo.Migrations.AddKnowledgeSearch do
  use Ecto.Migration

  def up do
    # 1. Add tsvector generated column to knowledge_chunks for full-text search
    execute("""
    ALTER TABLE knowledge_chunks
    ADD COLUMN search_vector tsvector
    GENERATED ALWAYS AS (to_tsvector('english', coalesce(content, ''))) STORED
    """)

    # 2. Create GIN index on search_vector for fast full-text search
    create index(:knowledge_chunks, [:search_vector],
             using: :gin,
             name: :knowledge_chunks_search_vector_idx
           )

    # 3. Create agent_knowledge_sources join table
    create table(:agent_knowledge_sources, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :agent_id, references(:agents, type: :binary_id, on_delete: :delete_all), null: false

      add :knowledge_source_id,
          references(:knowledge_sources, type: :binary_id, on_delete: :delete_all),
          null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:agent_knowledge_sources, [:agent_id, :knowledge_source_id])
    create index(:agent_knowledge_sources, [:knowledge_source_id])

    # 4. Create knowledge_hybrid_search SQL function using RRF (Reciprocal Rank Fusion)
    execute("""
    CREATE OR REPLACE FUNCTION knowledge_hybrid_search(
      query_text text,
      query_embedding vector(1536),
      source_ids uuid[],
      match_count int DEFAULT 10,
      rrf_k int DEFAULT 50,
      similarity_threshold float DEFAULT 0.3
    )
    RETURNS TABLE(
      chunk_id uuid,
      content text,
      chunk_index int,
      knowledge_source_id uuid,
      semantic_rank bigint,
      keyword_rank bigint,
      rrf_score numeric
    )
    LANGUAGE SQL STABLE AS $$
      WITH semantic AS (
        SELECT kc.id, kc.content, kc.chunk_index, kc.knowledge_source_id,
               rank() OVER (ORDER BY kc.embedding <=> query_embedding) AS rank_ix
        FROM knowledge_chunks kc
        WHERE kc.knowledge_source_id = ANY(source_ids)
          AND kc.embedding IS NOT NULL
          AND 1 - (kc.embedding <=> query_embedding) >= similarity_threshold
        ORDER BY kc.embedding <=> query_embedding
        LIMIT match_count * 2
      ),
      keyword AS (
        SELECT kc.id, kc.content, kc.chunk_index, kc.knowledge_source_id,
               rank() OVER (ORDER BY ts_rank_cd(kc.search_vector, plainto_tsquery('english', query_text)) DESC) AS rank_ix
        FROM knowledge_chunks kc
        WHERE kc.knowledge_source_id = ANY(source_ids)
          AND kc.search_vector @@ plainto_tsquery('english', query_text)
        ORDER BY rank_ix
        LIMIT match_count * 2
      )
      SELECT
        COALESCE(s.id, k.id) AS chunk_id,
        COALESCE(s.content, k.content) AS content,
        COALESCE(s.chunk_index, k.chunk_index) AS chunk_index,
        COALESCE(s.knowledge_source_id, k.knowledge_source_id) AS knowledge_source_id,
        s.rank_ix AS semantic_rank,
        k.rank_ix AS keyword_rank,
        COALESCE(1.0 / (rrf_k + s.rank_ix), 0.0) +
        COALESCE(1.0 / (rrf_k + k.rank_ix), 0.0) AS rrf_score
      FROM semantic s
      FULL OUTER JOIN keyword k ON s.id = k.id
      ORDER BY rrf_score DESC
      LIMIT match_count;
    $$;
    """)
  end

  def down do
    execute("DROP FUNCTION IF EXISTS knowledge_hybrid_search")

    drop table(:agent_knowledge_sources)

    drop index(:knowledge_chunks, [:search_vector], name: :knowledge_chunks_search_vector_idx)

    execute("ALTER TABLE knowledge_chunks DROP COLUMN search_vector")
  end
end
