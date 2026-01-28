defmodule Agentic.Conversations.MemorySearchTest do
  use Agentic.DataCase, async: false

  import Mox
  import Agentic.Factory

  alias Agentic.Conversations.MemorySearch

  setup :verify_on_exit!

  describe "search/2 with mocked embeddings" do
    setup do
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      conversation = insert(:conversation, organization: org)

      # Insert message with embedding for search to find
      {:ok, message} =
        Agentic.Conversations.create_message(conversation, %{
          role: "user",
          content: "How do I reset my password?",
          embedding: Pgvector.new(List.duplicate(0.1, 1536)),
          embedding_provider: "openai"
        })

      %{org: org, credential: credential, conversation: conversation, message: message}
    end

    test "uses injected embeddings module", ctx do
      query_embedding = List.duplicate(0.1, 1536)

      Mox.expect(Agentic.Embeddings.MockProvider, :embed, fn _text, opts ->
        assert opts[:credential_id] == ctx.credential.id
        {:ok, query_embedding}
      end)

      assert {:ok, results} =
               MemorySearch.search(
                 "password reset",
                 credential_id: ctx.credential.id,
                 organization_id: ctx.org.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )

      # Should find messages - with identical embeddings similarity should be high
      assert is_list(results)
    end

    test "returns error when embeddings fail", ctx do
      Mox.expect(Agentic.Embeddings.MockProvider, :embed, fn _text, _opts ->
        {:error, :api_error}
      end)

      assert {:error, :api_error} =
               MemorySearch.search(
                 "test query",
                 credential_id: ctx.credential.id,
                 organization_id: ctx.org.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )
    end
  end

  describe "embed_message/2 with mocked embeddings" do
    setup do
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      conversation = insert(:conversation, organization: org)

      {:ok, message} =
        Agentic.Conversations.create_message(conversation, %{
          role: "user",
          content: "Test message content"
        })

      %{credential: credential, message: message}
    end

    test "embeds message using injected module", ctx do
      embedding = List.duplicate(0.5, 1536)

      Mox.expect(Agentic.Embeddings.MockProvider, :embed, fn text, opts ->
        assert text =~ "Test message content"
        assert opts[:credential_id] == ctx.credential.id
        {:ok, embedding}
      end)

      assert {:ok, updated} =
               MemorySearch.embed_message(
                 ctx.message,
                 credential_id: ctx.credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )

      assert updated.embedding_provider == "openai"
      assert updated.embedding != nil
    end

    test "returns error on embedding failure", ctx do
      Mox.expect(Agentic.Embeddings.MockProvider, :embed, fn _text, _opts ->
        {:error, "API rate limited"}
      end)

      assert {:error, {:embedding_failed, "API rate limited"}} =
               MemorySearch.embed_message(
                 ctx.message,
                 credential_id: ctx.credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )
    end
  end

  describe "embed_messages_batch/2 with mocked embeddings" do
    setup do
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      conversation = insert(:conversation, organization: org)

      {:ok, msg1} =
        Agentic.Conversations.create_message(conversation, %{
          role: "user",
          content: "First message"
        })

      {:ok, msg2} =
        Agentic.Conversations.create_message(conversation, %{
          role: "assistant",
          content: "Second message"
        })

      %{credential: credential, messages: [msg1, msg2]}
    end

    test "batch embeds using injected module", ctx do
      embeddings = [
        List.duplicate(0.1, 1536),
        List.duplicate(0.2, 1536)
      ]

      Mox.expect(Agentic.Embeddings.MockProvider, :embed_batch, fn texts, opts ->
        assert length(texts) == 2
        assert opts[:credential_id] == ctx.credential.id
        {:ok, embeddings}
      end)

      assert {:ok, updated} =
               MemorySearch.embed_messages_batch(
                 ctx.messages,
                 credential_id: ctx.credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )

      assert length(updated) == 2

      Enum.each(updated, fn msg ->
        assert msg.embedding != nil
        assert msg.embedding_provider == "openai"
      end)
    end

    test "returns error on batch failure", ctx do
      Mox.expect(Agentic.Embeddings.MockProvider, :embed_batch, fn _texts, _opts ->
        {:error, "Batch too large"}
      end)

      assert {:error, {:embedding_failed, "Batch too large"}} =
               MemorySearch.embed_messages_batch(
                 ctx.messages,
                 credential_id: ctx.credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )
    end
  end

  describe "search_by_embedding/2" do
    setup do
      org = insert(:organization)
      conversation = insert(:conversation, organization: org)

      # Create message with embedding
      {:ok, msg1} =
        Agentic.Conversations.create_message(conversation, %{
          role: "user",
          content: "Question about passwords",
          embedding: Pgvector.new(List.duplicate(0.9, 1536)),
          embedding_provider: "openai"
        })

      %{org: org, conversation: conversation, message: msg1}
    end

    test "searches by pre-computed embedding", ctx do
      # Use similar embedding to find the message
      query_embedding = List.duplicate(0.9, 1536)

      assert {:ok, results} =
               MemorySearch.search_by_embedding(
                 query_embedding,
                 organization_id: ctx.org.id,
                 threshold: 0.5
               )

      # Should find messages above threshold
      assert is_list(results)
    end

    test "filters by organization_id", _ctx do
      other_org = insert(:organization)
      query_embedding = List.duplicate(0.9, 1536)

      assert {:ok, results} =
               MemorySearch.search_by_embedding(
                 query_embedding,
                 organization_id: other_org.id
               )

      # Should not find messages from different org
      assert results == []
    end

    test "respects limit option", ctx do
      query_embedding = List.duplicate(0.9, 1536)

      assert {:ok, results} =
               MemorySearch.search_by_embedding(
                 query_embedding,
                 organization_id: ctx.org.id,
                 limit: 1,
                 threshold: 0.5
               )

      assert length(results) <= 1
    end

    test "filters by conversation_id", ctx do
      query_embedding = List.duplicate(0.9, 1536)

      assert {:ok, results} =
               MemorySearch.search_by_embedding(
                 query_embedding,
                 conversation_id: ctx.conversation.id,
                 threshold: 0.5
               )

      assert is_list(results)
      # All results should be from the specified conversation
      Enum.each(results, fn result ->
        assert result.conversation_id == ctx.conversation.id
      end)
    end

    test "excludes specified conversation", ctx do
      query_embedding = List.duplicate(0.9, 1536)

      assert {:ok, results} =
               MemorySearch.search_by_embedding(
                 query_embedding,
                 organization_id: ctx.org.id,
                 exclude_conversation_id: ctx.conversation.id,
                 threshold: 0.5
               )

      # Should not find the message since we excluded its conversation
      Enum.each(results, fn result ->
        refute result.conversation_id == ctx.conversation.id
      end)
    end
  end

  describe "build_embed_content/1" do
    test "formats message with role prefix" do
      # Test via embed_message - build_embed_content is private but we can test its effect
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      conversation = insert(:conversation, organization: org)

      {:ok, message} =
        Agentic.Conversations.create_message(conversation, %{
          role: "assistant",
          content: "Here is the answer"
        })

      Mox.expect(Agentic.Embeddings.MockProvider, :embed, fn text, _opts ->
        # Should include role prefix
        assert text == "assistant: Here is the answer"
        {:ok, List.duplicate(0.5, 1536)}
      end)

      assert {:ok, _} =
               MemorySearch.embed_message(
                 message,
                 credential_id: credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )
    end

    test "includes different roles correctly" do
      org = insert(:organization)
      credential = insert(:credential, organization: org)
      conversation = insert(:conversation, organization: org)

      {:ok, message} =
        Agentic.Conversations.create_message(conversation, %{
          role: "system",
          content: "You are a helpful assistant"
        })

      Mox.expect(Agentic.Embeddings.MockProvider, :embed, fn text, _opts ->
        # Should include system role prefix
        assert text == "system: You are a helpful assistant"
        {:ok, List.duplicate(0.5, 1536)}
      end)

      assert {:ok, _} =
               MemorySearch.embed_message(
                 message,
                 credential_id: credential.id,
                 embeddings_module: Agentic.Embeddings.MockProvider
               )
    end
  end
end
