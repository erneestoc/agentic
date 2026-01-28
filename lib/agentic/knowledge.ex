defmodule Agentic.Knowledge do
  @moduledoc """
  The Knowledge context manages knowledge sources and chunks for RAG-based retrieval.

  Knowledge sources are documents (PDFs, text files, markdown) uploaded by users
  that provide context for AI agents. Each source is processed into chunks that
  are embedded for semantic search.

  All queries in this context are scoped by organization_id for multi-tenant security.
  """

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.Knowledge.{KnowledgeSource, KnowledgeChunk, AgentKnowledgeSource}
  alias Agentic.Accounts.Organization

  ## Knowledge Sources

  @doc """
  Lists all knowledge sources for an organization.

  ## Options

    * `:status` - Filter by status (e.g., "ready", "processing")

  ## Examples

      iex> list_knowledge_sources(organization)
      [%KnowledgeSource{}, ...]

      iex> list_knowledge_sources(organization, status: "ready")
      [%KnowledgeSource{}, ...]

  """
  def list_knowledge_sources(%Organization{} = org, opts \\ []) do
    KnowledgeSource
    |> where([ks], ks.organization_id == ^org.id)
    |> filter_by_status(Keyword.get(opts, :status))
    |> order_by([ks], desc: ks.inserted_at)
    |> Repo.all()
  end

  defp filter_by_status(query, nil), do: query
  defp filter_by_status(query, status), do: where(query, [ks], ks.status == ^status)

  @doc """
  Gets a single knowledge source scoped to an organization.

  Raises `Ecto.NoResultsError` if the KnowledgeSource does not exist
  or does not belong to the given organization.

  ## Examples

      iex> get_knowledge_source!("123", organization)
      %KnowledgeSource{}

      iex> get_knowledge_source!("456", wrong_organization)
      ** (Ecto.NoResultsError)

  """
  def get_knowledge_source!(id, %Organization{} = org) do
    KnowledgeSource
    |> where([ks], ks.id == ^id and ks.organization_id == ^org.id)
    |> Repo.one!()
  end

  @doc false
  # Unscoped version - use only in workers/internal contexts where org ownership
  # has already been verified. Prefer get_knowledge_source!/2 in web-facing code.
  def get_knowledge_source!(id), do: Repo.get!(KnowledgeSource, id)

  @doc """
  Gets a single knowledge source scoped to an organization.

  Returns `{:ok, source}` if found, or `{:error, :not_found}` if the source
  does not exist or does not belong to the given organization.

  ## Examples

      iex> get_knowledge_source("123", organization)
      {:ok, %KnowledgeSource{}}

      iex> get_knowledge_source("456", wrong_organization)
      {:error, :not_found}

  """
  def get_knowledge_source(id, %Organization{} = org) do
    case KnowledgeSource
         |> where([ks], ks.id == ^id and ks.organization_id == ^org.id)
         |> Repo.one() do
      nil -> {:error, :not_found}
      source -> {:ok, source}
    end
  end

  @doc false
  # Unscoped version - use only in workers/internal contexts where org ownership
  # has already been verified. Prefer get_knowledge_source/2 in web-facing code.
  def get_knowledge_source(id), do: Repo.get(KnowledgeSource, id)

  @doc """
  Gets a knowledge source with its chunks preloaded, scoped to an organization.

  Raises `Ecto.NoResultsError` if the KnowledgeSource does not exist
  or does not belong to the given organization.

  ## Examples

      iex> get_knowledge_source_with_chunks!("123", organization)
      %KnowledgeSource{chunks: [%KnowledgeChunk{}, ...]}

  """
  def get_knowledge_source_with_chunks!(id, %Organization{} = org) do
    KnowledgeSource
    |> where([ks], ks.id == ^id and ks.organization_id == ^org.id)
    |> preload(:chunks)
    |> Repo.one!()
  end

  @doc false
  # Unscoped version - kept for backward compatibility with workers.
  def get_knowledge_source_with_chunks!(id) do
    KnowledgeSource
    |> preload(:chunks)
    |> Repo.get!(id)
  end

  @doc """
  Creates a knowledge source for an organization.

  ## Examples

      iex> create_knowledge_source(organization, %{name: "doc", file_name: "doc.pdf", file_type: "pdf"})
      {:ok, %KnowledgeSource{}}

      iex> create_knowledge_source(organization, %{})
      {:error, %Ecto.Changeset{}}

  """
  def create_knowledge_source(%Organization{} = org, attrs) do
    %KnowledgeSource{organization_id: org.id}
    |> KnowledgeSource.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a knowledge source.

  ## Examples

      iex> update_knowledge_source(source, %{name: "new name"})
      {:ok, %KnowledgeSource{}}

      iex> update_knowledge_source(source, %{file_type: "invalid"})
      {:error, %Ecto.Changeset{}}

  """
  def update_knowledge_source(%KnowledgeSource{} = source, attrs) do
    source
    |> KnowledgeSource.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Updates a knowledge source's status.

  Convenience function for status transitions during processing.

  ## Examples

      iex> update_status(source, "chunking")
      {:ok, %KnowledgeSource{status: "chunking"}}

  """
  def update_status(%KnowledgeSource{} = source, status) do
    update_knowledge_source(source, %{status: status})
  end

  @doc """
  Marks a knowledge source as failed with an error message.

  ## Examples

      iex> mark_failed(source, "Could not extract text from PDF")
      {:ok, %KnowledgeSource{status: "failed", error_message: "..."}}

  """
  def mark_failed(%KnowledgeSource{} = source, error_message) do
    update_knowledge_source(source, %{status: "failed", error_message: error_message})
  end

  @doc """
  Deletes a knowledge source and all its chunks (via cascade).

  ## Examples

      iex> delete_knowledge_source(source)
      {:ok, %KnowledgeSource{}}

      iex> delete_knowledge_source(source)
      {:error, %Ecto.Changeset{}}

  """
  def delete_knowledge_source(%KnowledgeSource{} = source) do
    Repo.delete(source)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking knowledge source changes.

  ## Examples

      iex> change_knowledge_source(source)
      %Ecto.Changeset{data: %KnowledgeSource{}}

  """
  def change_knowledge_source(%KnowledgeSource{} = source, attrs \\ %{}) do
    KnowledgeSource.changeset(source, attrs)
  end

  ## Knowledge Chunks

  @doc """
  Creates multiple chunks for a knowledge source.

  Performs a bulk insert for efficiency. Each chunk attrs map should contain
  :content and :chunk_index keys.

  ## Examples

      iex> create_chunks(source, [%{content: "chunk 1", chunk_index: 0}, %{content: "chunk 2", chunk_index: 1}])
      {:ok, 2}

  """
  def create_chunks(%KnowledgeSource{} = source, chunk_attrs_list)
      when is_list(chunk_attrs_list) do
    now = DateTime.utc_now(:second)

    entries =
      chunk_attrs_list
      |> Enum.map(fn attrs ->
        attrs
        |> Map.put(:knowledge_source_id, source.id)
        |> Map.put(:inserted_at, now)
        |> Map.put(:updated_at, now)
        |> Map.put_new(:metadata, %{})
      end)

    {count, _} = Repo.insert_all(KnowledgeChunk, entries)

    # Update the source's chunk count
    update_knowledge_source(source, %{chunk_count: count})

    {:ok, count}
  end

  @doc """
  Updates a chunk's embedding vector.

  ## Examples

      iex> update_chunk_embedding(chunk, [0.1, 0.2, ...], "openai")
      {:ok, %KnowledgeChunk{}}

  """
  def update_chunk_embedding(%KnowledgeChunk{} = chunk, embedding, provider)
      when is_list(embedding) do
    chunk
    |> KnowledgeChunk.embedding_changeset(%{
      embedding: Pgvector.new(embedding),
      embedding_provider: provider
    })
    |> Repo.update()
  end

  @doc """
  Counts the number of chunks for a knowledge source.

  ## Examples

      iex> count_chunks(source)
      42

  """
  def count_chunks(%KnowledgeSource{} = source) do
    KnowledgeChunk
    |> where([kc], kc.knowledge_source_id == ^source.id)
    |> Repo.aggregate(:count)
  end

  @doc """
  Lists all chunks for a knowledge source, ordered by chunk_index.

  ## Examples

      iex> list_chunks(source)
      [%KnowledgeChunk{chunk_index: 0}, %KnowledgeChunk{chunk_index: 1}, ...]

  """
  def list_chunks(%KnowledgeSource{} = source) do
    KnowledgeChunk
    |> where([kc], kc.knowledge_source_id == ^source.id)
    |> order_by([kc], asc: kc.chunk_index)
    |> Repo.all()
  end

  @doc """
  Gets a single chunk by ID.

  ## Examples

      iex> get_chunk!("123")
      %KnowledgeChunk{}

  """
  def get_chunk!(id), do: Repo.get!(KnowledgeChunk, id)

  ## Agent-Knowledge Source Associations

  @doc """
  Attaches a knowledge source to an agent.

  Returns `{:ok, association}` on success, `{:error, changeset}` on failure
  (e.g., duplicate attachment).

  ## Examples

      iex> attach_knowledge_source(agent, source)
      {:ok, %AgentKnowledgeSource{}}

      iex> attach_knowledge_source(agent, already_attached_source)
      {:error, %Ecto.Changeset{}}

  """
  def attach_knowledge_source(%Agentic.Agents.Agent{} = agent, %KnowledgeSource{} = source) do
    %AgentKnowledgeSource{}
    |> AgentKnowledgeSource.changeset(%{
      agent_id: agent.id,
      knowledge_source_id: source.id
    })
    |> Repo.insert()
  end

  @doc """
  Detaches a knowledge source from an agent.

  Returns `{:ok, association}` on success, `{:error, :not_found}` if not attached.

  ## Examples

      iex> detach_knowledge_source(agent, source)
      {:ok, %AgentKnowledgeSource{}}

      iex> detach_knowledge_source(agent, not_attached_source)
      {:error, :not_found}

  """
  def detach_knowledge_source(%Agentic.Agents.Agent{} = agent, %KnowledgeSource{} = source) do
    case Repo.get_by(AgentKnowledgeSource,
           agent_id: agent.id,
           knowledge_source_id: source.id
         ) do
      nil -> {:error, :not_found}
      association -> Repo.delete(association)
    end
  end

  @doc """
  Lists all knowledge sources attached to an agent.

  Returns only sources with status "ready" by default (they have processed content).

  ## Examples

      iex> list_agent_knowledge_sources(agent)
      [%KnowledgeSource{status: "ready"}, ...]

  """
  def list_agent_knowledge_sources(%Agentic.Agents.Agent{} = agent) do
    KnowledgeSource
    |> join(:inner, [ks], aks in AgentKnowledgeSource,
      on: aks.knowledge_source_id == ks.id and aks.agent_id == ^agent.id
    )
    |> where([ks], ks.status == "ready")
    |> order_by([ks], asc: ks.name)
    |> Repo.all()
  end

  @doc """
  Lists all knowledge source IDs attached to an agent.

  Used by the search engine to scope queries.

  ## Examples

      iex> list_agent_knowledge_source_ids(agent)
      ["uuid-1", "uuid-2"]

  """
  def list_agent_knowledge_source_ids(%Agentic.Agents.Agent{} = agent) do
    AgentKnowledgeSource
    |> where([aks], aks.agent_id == ^agent.id)
    |> select([aks], aks.knowledge_source_id)
    |> Repo.all()
  end
end
