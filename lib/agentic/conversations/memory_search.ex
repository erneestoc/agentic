defmodule Agentic.Conversations.MemorySearch do
  @moduledoc """
  Semantic search over conversation history using pgvector.

  Retrieves relevant messages from past conversations based on cosine similarity
  to a query embedding. Supports scoping by user, workflow, or conversation.
  """

  import Ecto.Query
  import Pgvector.Ecto.Query

  alias Agentic.Repo
  alias Agentic.Conversations.Message

  @default_limit 5
  @default_embeddings_module Agentic.Embeddings.OpenAI
  # Cosine similarity threshold (1.0 = identical)
  @default_threshold 0.8

  @doc """
  Search for similar messages based on query text.

  ## Options
    * `:credential_id` - Required. Credential for embedding provider.
    * `:user_id` - Scope to specific user's conversations (via external_metadata).
    * `:workflow_id` - Scope to specific workflow (via context).
    * `:conversation_id` - Scope to specific conversation.
    * `:organization_id` - Scope to organization (recommended for security).
    * `:limit` - Maximum messages to return (default: 5).
    * `:threshold` - Minimum similarity threshold (default: 0.8).
    * `:exclude_conversation_id` - Exclude messages from this conversation.

  ## Returns
    {:ok, messages} with similarity scores, or {:error, reason}

  ## Examples

      # Search across an organization
      MemorySearch.search("how to reset password",
        credential_id: cred_id,
        organization_id: org_id
      )

      # Search within a specific conversation
      MemorySearch.search("previous discussion about API keys",
        credential_id: cred_id,
        conversation_id: conv_id
      )
  """
  def search(query_text, opts \\ []) do
    embeddings_module = Keyword.get(opts, :embeddings_module, @default_embeddings_module)

    with {:ok, query_embedding} <- generate_query_embedding(query_text, opts, embeddings_module) do
      search_by_embedding(query_embedding, opts)
    end
  end

  @doc """
  Search using a pre-computed embedding vector.

  Useful when you already have an embedding and want to avoid another API call.
  """
  def search_by_embedding(query_embedding, opts \\ []) when is_list(query_embedding) do
    limit = Keyword.get(opts, :limit, @default_limit)
    threshold = Keyword.get(opts, :threshold, @default_threshold)

    query_vector = Pgvector.new(query_embedding)

    # Build base query with similarity calculation
    # Using 1 - cosine_distance to get similarity (1.0 = identical, 0.0 = orthogonal)
    base_query =
      from m in Message,
        join: c in assoc(m, :conversation),
        where: not is_nil(m.embedding),
        select: %{
          id: m.id,
          role: m.role,
          content: m.content,
          conversation_id: m.conversation_id,
          inserted_at: m.inserted_at,
          similarity: 1 - cosine_distance(m.embedding, ^query_vector)
        }

    # Apply scope filters and ordering
    query =
      base_query
      |> apply_scope_filters(opts)
      |> where([m, c], fragment("1 - (? <=> ?)", m.embedding, ^query_vector) >= ^threshold)
      |> order_by([m, c], asc: cosine_distance(m.embedding, ^query_vector))
      |> limit(^limit)

    {:ok, Repo.all(query)}
  end

  @doc """
  Embed a message and store the embedding.

  Returns the message with embedding added.

  ## Options
    * `:credential_id` - Required. Credential for embedding provider.
  """
  def embed_message(%Message{} = message, opts \\ []) do
    credential_id = Keyword.fetch!(opts, :credential_id)
    embeddings_module = Keyword.get(opts, :embeddings_module, @default_embeddings_module)
    content_to_embed = build_embed_content(message)

    case embeddings_module.embed(content_to_embed, credential_id: credential_id) do
      {:ok, embedding} ->
        message
        |> Message.changeset(%{
          embedding: Pgvector.new(embedding),
          embedding_provider: "openai"
        })
        |> Repo.update()

      {:error, reason} ->
        {:error, {:embedding_failed, reason}}
    end
  end

  @doc """
  Embed multiple messages in batch.

  More efficient than calling embed_message/2 multiple times as it batches
  the embedding API call.

  ## Options
    * `:credential_id` - Required. Credential for embedding provider.
  """
  def embed_messages_batch(messages, opts \\ []) when is_list(messages) do
    credential_id = Keyword.fetch!(opts, :credential_id)
    embeddings_module = Keyword.get(opts, :embeddings_module, @default_embeddings_module)

    texts = Enum.map(messages, &build_embed_content/1)

    case embeddings_module.embed_batch(texts, credential_id: credential_id) do
      {:ok, embeddings} ->
        results =
          Enum.zip(messages, embeddings)
          |> Enum.map(fn {message, embedding} ->
            message
            |> Message.changeset(%{
              embedding: Pgvector.new(embedding),
              embedding_provider: "openai"
            })
            |> Repo.update()
          end)

        if Enum.all?(results, &match?({:ok, _}, &1)) do
          {:ok, Enum.map(results, fn {:ok, m} -> m end)}
        else
          {:error, {:partial_failure, results}}
        end

      {:error, reason} ->
        {:error, {:embedding_failed, reason}}
    end
  end

  # Private functions

  defp generate_query_embedding(query_text, opts, embeddings_module) do
    credential_id = Keyword.fetch!(opts, :credential_id)
    embeddings_module.embed(query_text, credential_id: credential_id)
  end

  defp apply_scope_filters(query, opts) do
    query
    |> maybe_filter_organization(opts[:organization_id])
    |> maybe_filter_user(opts[:user_id])
    |> maybe_filter_workflow(opts[:workflow_id])
    |> maybe_filter_conversation(opts[:conversation_id])
    |> maybe_exclude_conversation(opts[:exclude_conversation_id])
  end

  defp maybe_filter_organization(query, nil), do: query

  defp maybe_filter_organization(query, org_id) do
    where(query, [m, c], c.organization_id == ^org_id)
  end

  defp maybe_filter_user(query, nil), do: query

  defp maybe_filter_user(query, user_id) do
    # Filter by user_id stored in external_metadata JSON field
    where(query, [m, c], fragment("? ->> 'user_id' = ?", c.external_metadata, ^user_id))
  end

  defp maybe_filter_workflow(query, nil), do: query

  defp maybe_filter_workflow(query, workflow_id) do
    # Workflow association via context field
    where(query, [m, c], fragment("? ->> 'workflow_id' = ?", c.context, ^workflow_id))
  end

  defp maybe_filter_conversation(query, nil), do: query

  defp maybe_filter_conversation(query, conversation_id) do
    where(query, [m, c], m.conversation_id == ^conversation_id)
  end

  defp maybe_exclude_conversation(query, nil), do: query

  defp maybe_exclude_conversation(query, conversation_id) do
    where(query, [m, c], m.conversation_id != ^conversation_id)
  end

  defp build_embed_content(%Message{role: role, content: content}) do
    # Format content for embedding - include role for context
    "#{role}: #{content || ""}"
  end
end
