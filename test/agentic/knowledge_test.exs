defmodule Agentic.KnowledgeTest do
  use Agentic.DataCase, async: true

  alias Agentic.Knowledge
  alias Agentic.Knowledge.AgentKnowledgeSource

  describe "multi-tenant isolation" do
    setup do
      org_a = insert(:organization)
      org_b = insert(:organization)
      source_a = insert(:knowledge_source, organization: org_a)
      source_b = insert(:knowledge_source, organization: org_b)

      %{org_a: org_a, org_b: org_b, source_a: source_a, source_b: source_b}
    end

    test "get_knowledge_source!/2 returns source for correct org", %{
      org_a: org_a,
      source_a: source_a
    } do
      result = Knowledge.get_knowledge_source!(source_a.id, org_a)
      assert result.id == source_a.id
      assert result.organization_id == org_a.id
    end

    test "get_knowledge_source!/2 raises for cross-tenant access", %{
      org_b: org_b,
      source_a: source_a
    } do
      assert_raise Ecto.NoResultsError, fn ->
        Knowledge.get_knowledge_source!(source_a.id, org_b)
      end
    end

    test "get_knowledge_source!/2 raises for non-existent id", %{org_a: org_a} do
      fake_id = Ecto.UUID.generate()

      assert_raise Ecto.NoResultsError, fn ->
        Knowledge.get_knowledge_source!(fake_id, org_a)
      end
    end

    test "get_knowledge_source/2 returns {:ok, source} for correct org", %{
      org_a: org_a,
      source_a: source_a
    } do
      assert {:ok, result} = Knowledge.get_knowledge_source(source_a.id, org_a)
      assert result.id == source_a.id
    end

    test "get_knowledge_source/2 returns {:error, :not_found} for cross-tenant access", %{
      org_b: org_b,
      source_a: source_a
    } do
      assert {:error, :not_found} = Knowledge.get_knowledge_source(source_a.id, org_b)
    end

    test "get_knowledge_source/2 returns {:error, :not_found} for non-existent id", %{
      org_a: org_a
    } do
      fake_id = Ecto.UUID.generate()
      assert {:error, :not_found} = Knowledge.get_knowledge_source(fake_id, org_a)
    end

    test "get_knowledge_source_with_chunks!/2 returns source for correct org", %{
      org_a: org_a,
      source_a: source_a
    } do
      result = Knowledge.get_knowledge_source_with_chunks!(source_a.id, org_a)
      assert result.id == source_a.id
      assert Ecto.assoc_loaded?(result.chunks)
    end

    test "get_knowledge_source_with_chunks!/2 raises for cross-tenant access", %{
      org_b: org_b,
      source_a: source_a
    } do
      assert_raise Ecto.NoResultsError, fn ->
        Knowledge.get_knowledge_source_with_chunks!(source_a.id, org_b)
      end
    end
  end

  describe "list_knowledge_sources/2" do
    test "returns only sources for the given organization" do
      org_a = insert(:organization)
      org_b = insert(:organization)
      source_a = insert(:knowledge_source, organization: org_a)
      _source_b = insert(:knowledge_source, organization: org_b)

      results = Knowledge.list_knowledge_sources(org_a)
      assert length(results) == 1
      assert hd(results).id == source_a.id
    end

    test "filters by status when status option is provided" do
      org = insert(:organization)
      _ready_source = insert(:knowledge_source, organization: org, status: "ready")
      _uploading_source = insert(:knowledge_source, organization: org, status: "uploading")

      ready_results = Knowledge.list_knowledge_sources(org, status: "ready")
      assert length(ready_results) == 1
      assert hd(ready_results).status == "ready"

      uploading_results = Knowledge.list_knowledge_sources(org, status: "uploading")
      assert length(uploading_results) == 1
      assert hd(uploading_results).status == "uploading"
    end
  end

  describe "create_knowledge_source/2" do
    test "creates a source scoped to the organization" do
      org = insert(:organization)

      attrs = %{
        name: "Test Doc",
        file_name: "test.pdf",
        file_type: "pdf",
        file_size: 1024
      }

      assert {:ok, source} = Knowledge.create_knowledge_source(org, attrs)
      assert source.organization_id == org.id
      assert source.name == "Test Doc"
      assert source.status == "uploading"
    end

    test "returns error changeset for invalid attrs" do
      org = insert(:organization)
      assert {:error, %Ecto.Changeset{}} = Knowledge.create_knowledge_source(org, %{})
    end
  end

  describe "update_knowledge_source/2" do
    test "updates the source with valid attrs" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org, name: "Old Name")

      assert {:ok, updated} = Knowledge.update_knowledge_source(source, %{name: "New Name"})
      assert updated.name == "New Name"
    end

    test "returns error changeset for invalid file_type" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      assert {:error, %Ecto.Changeset{}} =
               Knowledge.update_knowledge_source(source, %{file_type: "invalid"})
    end
  end

  describe "update_status/2" do
    test "updates source status" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org, status: "uploading")

      assert {:ok, updated} = Knowledge.update_status(source, "extracting_text")
      assert updated.status == "extracting_text"
    end

    test "transitions through processing pipeline statuses" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org, status: "uploading")

      assert {:ok, s1} = Knowledge.update_status(source, "extracting_text")
      assert s1.status == "extracting_text"

      assert {:ok, s2} = Knowledge.update_status(s1, "chunking")
      assert s2.status == "chunking"

      assert {:ok, s3} = Knowledge.update_status(s2, "embedding")
      assert s3.status == "embedding"

      assert {:ok, s4} = Knowledge.update_status(s3, "ready")
      assert s4.status == "ready"
    end

    test "returns error for invalid status" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      assert {:error, %Ecto.Changeset{}} = Knowledge.update_status(source, "nonexistent_status")
    end
  end

  describe "mark_failed/2" do
    test "marks source as failed with error message" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org, status: "extracting_text")

      assert {:ok, failed} = Knowledge.mark_failed(source, "Could not extract text from PDF")
      assert failed.status == "failed"
      assert failed.error_message == "Could not extract text from PDF"
    end
  end

  describe "change_knowledge_source/2" do
    test "returns a changeset for the source" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      changeset = Knowledge.change_knowledge_source(source)
      assert %Ecto.Changeset{} = changeset
      assert changeset.data.id == source.id
    end

    test "returns a changeset with attrs applied" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      changeset = Knowledge.change_knowledge_source(source, %{name: "Updated"})
      assert %Ecto.Changeset{} = changeset
      assert Ecto.Changeset.get_change(changeset, :name) == "Updated"
    end
  end

  describe "delete_knowledge_source/1" do
    test "deletes the source" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      assert {:ok, _} = Knowledge.delete_knowledge_source(source)
      assert {:error, :not_found} = Knowledge.get_knowledge_source(source.id, org)
    end
  end

  describe "create_chunks/2" do
    test "creates chunks for a knowledge source" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      chunk_attrs = [
        %{content: "First chunk content", chunk_index: 0},
        %{content: "Second chunk content", chunk_index: 1},
        %{content: "Third chunk content", chunk_index: 2}
      ]

      assert {:ok, 3} = Knowledge.create_chunks(source, chunk_attrs)

      # Verify chunks exist in DB
      chunks = Knowledge.list_chunks(source)
      assert length(chunks) == 3
      assert Enum.map(chunks, & &1.chunk_index) == [0, 1, 2]
    end

    test "updates source chunk_count after creating chunks" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org, chunk_count: 0)

      chunk_attrs = [
        %{content: "Chunk A", chunk_index: 0},
        %{content: "Chunk B", chunk_index: 1}
      ]

      assert {:ok, 2} = Knowledge.create_chunks(source, chunk_attrs)

      # Refetch source to check chunk_count was updated
      updated = Knowledge.get_knowledge_source!(source.id, org)
      assert updated.chunk_count == 2
    end

    test "sets default metadata for chunks" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      chunk_attrs = [%{content: "Content", chunk_index: 0}]

      assert {:ok, 1} = Knowledge.create_chunks(source, chunk_attrs)

      [chunk] = Knowledge.list_chunks(source)
      assert chunk.metadata == %{}
    end
  end

  describe "update_chunk_embedding/3" do
    test "updates a chunk's embedding vector and provider" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)
      chunk = insert(:knowledge_chunk, knowledge_source: source)

      embedding = Enum.map(1..1536, fn _ -> :rand.uniform() end)

      assert {:ok, updated} = Knowledge.update_chunk_embedding(chunk, embedding, "openai")
      assert updated.embedding_provider == "openai"
      assert updated.embedding != nil
    end
  end

  describe "count_chunks/1" do
    test "returns the number of chunks for a source" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      assert Knowledge.count_chunks(source) == 0

      insert(:knowledge_chunk, knowledge_source: source, chunk_index: 0)
      insert(:knowledge_chunk, knowledge_source: source, chunk_index: 1)

      assert Knowledge.count_chunks(source) == 2
    end

    test "does not count chunks from other sources" do
      org = insert(:organization)
      source_a = insert(:knowledge_source, organization: org)
      source_b = insert(:knowledge_source, organization: org)

      insert(:knowledge_chunk, knowledge_source: source_a, chunk_index: 0)
      insert(:knowledge_chunk, knowledge_source: source_b, chunk_index: 0)

      assert Knowledge.count_chunks(source_a) == 1
    end
  end

  describe "list_chunks/1" do
    test "returns chunks ordered by chunk_index" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      # Insert in reverse order to verify ordering
      insert(:knowledge_chunk, knowledge_source: source, chunk_index: 2, content: "Third")
      insert(:knowledge_chunk, knowledge_source: source, chunk_index: 0, content: "First")
      insert(:knowledge_chunk, knowledge_source: source, chunk_index: 1, content: "Second")

      chunks = Knowledge.list_chunks(source)
      assert length(chunks) == 3
      assert Enum.map(chunks, & &1.chunk_index) == [0, 1, 2]
      assert Enum.map(chunks, & &1.content) == ["First", "Second", "Third"]
    end

    test "returns empty list when source has no chunks" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      assert Knowledge.list_chunks(source) == []
    end
  end

  describe "get_chunk!/1" do
    test "returns chunk by id" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)
      chunk = insert(:knowledge_chunk, knowledge_source: source)

      result = Knowledge.get_chunk!(chunk.id)
      assert result.id == chunk.id
    end

    test "raises for non-existent id" do
      assert_raise Ecto.NoResultsError, fn ->
        Knowledge.get_chunk!(Ecto.UUID.generate())
      end
    end
  end

  describe "attach_knowledge_source/2" do
    test "attaches a knowledge source to an agent" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      source = insert(:knowledge_source, organization: org)

      assert {:ok, %AgentKnowledgeSource{} = assoc} =
               Knowledge.attach_knowledge_source(agent, source)

      assert assoc.agent_id == agent.id
      assert assoc.knowledge_source_id == source.id
    end

    test "returns error when attaching duplicate" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      source = insert(:knowledge_source, organization: org)

      assert {:ok, _} = Knowledge.attach_knowledge_source(agent, source)
      assert {:error, %Ecto.Changeset{}} = Knowledge.attach_knowledge_source(agent, source)
    end
  end

  describe "detach_knowledge_source/2" do
    test "detaches a knowledge source from an agent" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      source = insert(:knowledge_source, organization: org)

      {:ok, _} = Knowledge.attach_knowledge_source(agent, source)
      assert {:ok, %AgentKnowledgeSource{}} = Knowledge.detach_knowledge_source(agent, source)

      # Verify it's detached
      assert Knowledge.list_agent_knowledge_source_ids(agent) == []
    end

    test "returns error when source is not attached" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      source = insert(:knowledge_source, organization: org)

      assert {:error, :not_found} = Knowledge.detach_knowledge_source(agent, source)
    end
  end

  describe "list_agent_knowledge_sources/1" do
    test "lists ready knowledge sources attached to an agent" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      ready_source = insert(:knowledge_source, organization: org, status: "ready")
      uploading_source = insert(:knowledge_source, organization: org, status: "uploading")

      {:ok, _} = Knowledge.attach_knowledge_source(agent, ready_source)
      {:ok, _} = Knowledge.attach_knowledge_source(agent, uploading_source)

      sources = Knowledge.list_agent_knowledge_sources(agent)
      assert length(sources) == 1
      assert hd(sources).id == ready_source.id
    end

    test "returns empty list when agent has no attached sources" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)

      assert Knowledge.list_agent_knowledge_sources(agent) == []
    end
  end

  describe "list_agent_knowledge_source_ids/1" do
    test "lists source IDs attached to an agent" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      source_a = insert(:knowledge_source, organization: org)
      source_b = insert(:knowledge_source, organization: org)

      {:ok, _} = Knowledge.attach_knowledge_source(agent, source_a)
      {:ok, _} = Knowledge.attach_knowledge_source(agent, source_b)

      ids = Knowledge.list_agent_knowledge_source_ids(agent)
      assert length(ids) == 2
      assert source_a.id in ids
      assert source_b.id in ids
    end

    test "returns empty list when agent has no attached sources" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)

      assert Knowledge.list_agent_knowledge_source_ids(agent) == []
    end
  end
end
