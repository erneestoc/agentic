defmodule Agentic.KnowledgeTest do
  use Agentic.DataCase, async: true

  alias Agentic.Knowledge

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
  end

  describe "delete_knowledge_source/1" do
    test "deletes the source" do
      org = insert(:organization)
      source = insert(:knowledge_source, organization: org)

      assert {:ok, _} = Knowledge.delete_knowledge_source(source)
      assert {:error, :not_found} = Knowledge.get_knowledge_source(source.id, org)
    end
  end
end
