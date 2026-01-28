defmodule Agentic.Knowledge.AgentKnowledgeSourceTest do
  use Agentic.DataCase, async: true

  alias Agentic.Knowledge.AgentKnowledgeSource

  describe "changeset/2" do
    test "valid changeset with agent_id and knowledge_source_id" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      source = insert(:knowledge_source, organization: org)

      attrs = %{
        agent_id: agent.id,
        knowledge_source_id: source.id
      }

      changeset = AgentKnowledgeSource.changeset(%AgentKnowledgeSource{}, attrs)
      assert changeset.valid?
    end

    test "invalid changeset when agent_id is missing" do
      attrs = %{knowledge_source_id: Ecto.UUID.generate()}

      changeset = AgentKnowledgeSource.changeset(%AgentKnowledgeSource{}, attrs)
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).agent_id
    end

    test "invalid changeset when knowledge_source_id is missing" do
      attrs = %{agent_id: Ecto.UUID.generate()}

      changeset = AgentKnowledgeSource.changeset(%AgentKnowledgeSource{}, attrs)
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).knowledge_source_id
    end

    test "invalid changeset when all fields are missing" do
      changeset = AgentKnowledgeSource.changeset(%AgentKnowledgeSource{}, %{})
      refute changeset.valid?

      errors = errors_on(changeset)
      assert "can't be blank" in errors.agent_id
      assert "can't be blank" in errors.knowledge_source_id
    end

    test "enforces unique constraint on agent_id and knowledge_source_id" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      source = insert(:knowledge_source, organization: org)

      attrs = %{agent_id: agent.id, knowledge_source_id: source.id}

      # Insert the first association
      {:ok, _} =
        %AgentKnowledgeSource{}
        |> AgentKnowledgeSource.changeset(attrs)
        |> Repo.insert()

      # Attempt duplicate
      {:error, changeset} =
        %AgentKnowledgeSource{}
        |> AgentKnowledgeSource.changeset(attrs)
        |> Repo.insert()

      refute changeset.valid?
      assert "has already been taken" in errors_on(changeset).agent_id
    end
  end
end
