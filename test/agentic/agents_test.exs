defmodule Agentic.AgentsTest do
  use Agentic.DataCase, async: true

  import Agentic.Factory

  alias Agentic.Agents
  alias Agentic.Agents.{Agent, Prompt, Tool}

  ## Agents

  describe "list_agents/1" do
    test "returns agents for the given organization" do
      org = insert(:organization)
      agent1 = insert(:agent, organization: org)
      agent2 = insert(:agent, organization: org)

      result = Agents.list_agents(org)
      ids = Enum.map(result, & &1.id)
      assert agent1.id in ids
      assert agent2.id in ids
    end

    test "excludes agents from other organizations" do
      org1 = insert(:organization)
      org2 = insert(:organization)
      insert(:agent, organization: org1)
      insert(:agent, organization: org2)

      result = Agents.list_agents(org1)
      assert length(result) == 1
    end

    test "orders by name ascending" do
      org = insert(:organization)
      insert(:agent, organization: org, name: "Zebra Agent")
      insert(:agent, organization: org, name: "Alpha Agent")

      [first, second] = Agents.list_agents(org)
      assert first.name == "Alpha Agent"
      assert second.name == "Zebra Agent"
    end
  end

  describe "list_enabled_agents/1" do
    test "returns only enabled agents" do
      org = insert(:organization)
      insert(:agent, organization: org, enabled: true, name: "Enabled")
      insert(:agent, organization: org, enabled: false, name: "Disabled")

      result = Agents.list_enabled_agents(org)
      assert length(result) == 1
      assert hd(result).name == "Enabled"
    end
  end

  describe "get_agent!/1" do
    test "returns the agent with the given id" do
      agent = insert(:agent)
      fetched = Agents.get_agent!(agent.id)
      assert fetched.id == agent.id
    end

    test "raises when agent does not exist" do
      assert_raise Ecto.NoResultsError, fn ->
        Agents.get_agent!(Ecto.UUID.generate())
      end
    end
  end

  describe "get_agent_with_config!/1" do
    test "returns agent with preloaded associations" do
      agent = insert(:agent)
      fetched = Agents.get_agent_with_config!(agent.id)

      assert fetched.id == agent.id
      assert fetched.prompts == []
      assert fetched.tools == []
    end
  end

  describe "create_agent/2" do
    test "creates an agent with valid attrs" do
      org = insert(:organization)

      attrs = %{
        name: "My Agent",
        description: "A helpful agent",
        model_provider: "openai_compatible",
        model_name: "gpt-4o-mini",
        temperature: 0.5,
        max_tokens: 500,
        system_prompt: "You are helpful."
      }

      assert {:ok, %Agent{} = agent} = Agents.create_agent(org, attrs)
      assert agent.name == "My Agent"
      assert agent.model_provider == "openai_compatible"
      assert agent.organization_id == org.id
      assert agent.enabled == true
    end

    test "returns error with invalid attrs (missing name)" do
      org = insert(:organization)
      assert {:error, changeset} = Agents.create_agent(org, %{})
      errors = errors_on(changeset)
      assert errors[:name] == ["can't be blank"]
      assert errors[:model_provider] == ["can't be blank"]
      assert errors[:model_name] == ["can't be blank"]
    end

    test "returns error with invalid model_provider" do
      org = insert(:organization)
      attrs = %{name: "Test", model_provider: "invalid", model_name: "gpt-4"}
      assert {:error, changeset} = Agents.create_agent(org, attrs)
      assert %{model_provider: ["is invalid"]} = errors_on(changeset)
    end

    test "validates temperature range" do
      org = insert(:organization)

      attrs = %{
        name: "Test",
        model_provider: "openai_compatible",
        model_name: "gpt-4",
        temperature: 3.0
      }

      assert {:error, changeset} = Agents.create_agent(org, attrs)
      assert %{temperature: [_]} = errors_on(changeset)
    end
  end

  describe "update_agent/2" do
    test "updates an existing agent" do
      agent = insert(:agent)
      assert {:ok, updated} = Agents.update_agent(agent, %{name: "Updated Agent"})
      assert updated.name == "Updated Agent"
    end

    test "returns error with invalid attrs" do
      agent = insert(:agent)
      assert {:error, changeset} = Agents.update_agent(agent, %{name: ""})
      assert %{name: ["can't be blank"]} = errors_on(changeset)
    end
  end

  describe "enable_agent/1" do
    test "enables a disabled agent" do
      agent = insert(:agent, enabled: false)
      assert {:ok, enabled} = Agents.enable_agent(agent)
      assert enabled.enabled == true
    end
  end

  describe "disable_agent/1" do
    test "disables an enabled agent" do
      agent = insert(:agent, enabled: true)
      assert {:ok, disabled} = Agents.disable_agent(agent)
      assert disabled.enabled == false
    end
  end

  describe "delete_agent/1" do
    test "deletes an agent" do
      agent = insert(:agent)
      assert {:ok, %Agent{}} = Agents.delete_agent(agent)

      assert_raise Ecto.NoResultsError, fn ->
        Agents.get_agent!(agent.id)
      end
    end
  end

  describe "change_agent/2" do
    test "returns a changeset" do
      agent = insert(:agent)
      changeset = Agents.change_agent(agent, %{name: "New Name"})
      assert %Ecto.Changeset{} = changeset
    end
  end

  ## Prompts

  describe "list_prompts/1" do
    test "returns prompts for the given agent" do
      agent = insert(:agent)
      {:ok, prompt} = Agents.create_prompt(agent, %{name: "greeting", content: "Hello {{name}}"})

      result = Agents.list_prompts(agent)
      assert length(result) == 1
      assert hd(result).id == prompt.id
    end
  end

  describe "get_active_prompt/2" do
    test "returns the active prompt by name" do
      agent = insert(:agent)

      {:ok, _p1} =
        Agents.create_prompt(agent, %{name: "greeting", content: "V1", is_active: false})

      {:ok, p2} =
        Agents.create_prompt(agent, %{
          name: "greeting",
          content: "V2",
          is_active: true,
          version: 2
        })

      active = Agents.get_active_prompt(agent, "greeting")
      assert active.id == p2.id
    end

    test "returns nil for non-existent prompt name" do
      agent = insert(:agent)
      assert is_nil(Agents.get_active_prompt(agent, "nonexistent"))
    end
  end

  describe "create_prompt/2" do
    test "creates a prompt with valid attrs" do
      agent = insert(:agent)
      attrs = %{name: "system", content: "You are a {{role}}"}

      assert {:ok, %Prompt{} = prompt} = Agents.create_prompt(agent, attrs)
      assert prompt.name == "system"
      assert prompt.content == "You are a {{role}}"
      assert prompt.variables == ["role"]
    end

    test "returns error with missing required fields" do
      agent = insert(:agent)
      assert {:error, changeset} = Agents.create_prompt(agent, %{})
      errors = errors_on(changeset)
      assert errors[:name] == ["can't be blank"]
      assert errors[:content] == ["can't be blank"]
    end
  end

  describe "create_prompt_version/2" do
    test "creates a new version of a prompt" do
      agent = insert(:agent)
      {:ok, prompt} = Agents.create_prompt(agent, %{name: "greeting", content: "V1"})

      {:ok, v2} = Agents.create_prompt_version(prompt, %{content: "V2 content"})
      assert v2.name == "greeting"
      assert v2.version == 2
      assert v2.content == "V2 content"
    end
  end

  describe "update_prompt/2" do
    test "updates an existing prompt" do
      agent = insert(:agent)
      {:ok, prompt} = Agents.create_prompt(agent, %{name: "test", content: "old"})

      assert {:ok, updated} = Agents.update_prompt(prompt, %{content: "new"})
      assert updated.content == "new"
    end
  end

  describe "activate_prompt/1" do
    test "activates a prompt and deactivates other versions with same name" do
      agent = insert(:agent)
      {:ok, p1} = Agents.create_prompt(agent, %{name: "greeting", content: "V1", is_active: true})

      {:ok, p2} =
        Agents.create_prompt(agent, %{
          name: "greeting",
          content: "V2",
          is_active: false,
          version: 2
        })

      assert {:ok, activated} = Agents.activate_prompt(p2)
      assert activated.is_active == true

      # p1 should be deactivated
      p1_reloaded = Agents.get_prompt!(p1.id)
      assert p1_reloaded.is_active == false
    end
  end

  describe "delete_prompt/1" do
    test "deletes a prompt" do
      agent = insert(:agent)
      {:ok, prompt} = Agents.create_prompt(agent, %{name: "test", content: "hello"})

      assert {:ok, %Prompt{}} = Agents.delete_prompt(prompt)

      assert_raise Ecto.NoResultsError, fn ->
        Agents.get_prompt!(prompt.id)
      end
    end
  end

  describe "change_prompt/2" do
    test "returns a changeset" do
      agent = insert(:agent)
      {:ok, prompt} = Agents.create_prompt(agent, %{name: "test", content: "hello"})

      changeset = Agents.change_prompt(prompt, %{content: "updated"})
      assert %Ecto.Changeset{} = changeset
    end
  end

  ## Tools

  describe "list_tools/1" do
    test "returns tools for the given agent" do
      agent = insert(:agent)

      {:ok, tool} =
        Agents.create_tool(agent, %{
          name: "search",
          type: "knowledge",
          description: "Search knowledge base"
        })

      result = Agents.list_tools(agent)
      assert length(result) == 1
      assert hd(result).id == tool.id
    end
  end

  describe "list_enabled_tools/1" do
    test "returns only enabled tools" do
      agent = insert(:agent)

      {:ok, _enabled} =
        Agents.create_tool(agent, %{name: "enabled_tool", type: "knowledge", enabled: true})

      {:ok, _disabled} =
        Agents.create_tool(agent, %{name: "disabled_tool", type: "knowledge", enabled: false})

      result = Agents.list_enabled_tools(agent)
      assert length(result) == 1
      assert hd(result).name == "enabled_tool"
    end
  end

  describe "get_tool!/1" do
    test "returns the tool with the given id" do
      agent = insert(:agent)
      {:ok, tool} = Agents.create_tool(agent, %{name: "test", type: "knowledge"})

      fetched = Agents.get_tool!(tool.id)
      assert fetched.id == tool.id
    end
  end

  describe "get_tool_by_name/2" do
    test "returns tool by name for agent" do
      agent = insert(:agent)
      {:ok, tool} = Agents.create_tool(agent, %{name: "search", type: "knowledge"})

      fetched = Agents.get_tool_by_name(agent, "search")
      assert fetched.id == tool.id
    end

    test "returns nil for non-existent tool name" do
      agent = insert(:agent)
      assert is_nil(Agents.get_tool_by_name(agent, "nonexistent"))
    end
  end

  describe "create_tool/2" do
    test "creates a tool with valid attrs" do
      agent = insert(:agent)

      attrs = %{
        name: "web_search",
        description: "Search the web",
        type: "http",
        config: %{"url" => "https://api.example.com"}
      }

      assert {:ok, %Tool{} = tool} = Agents.create_tool(agent, attrs)
      assert tool.name == "web_search"
      assert tool.type == "http"
    end

    test "returns error with invalid type" do
      agent = insert(:agent)
      attrs = %{name: "test", type: "invalid_type"}
      assert {:error, changeset} = Agents.create_tool(agent, attrs)
      assert %{type: ["is invalid"]} = errors_on(changeset)
    end

    test "validates function tools require parameters in schema" do
      agent = insert(:agent)
      attrs = %{name: "calc", type: "function", schema: %{}}
      assert {:error, changeset} = Agents.create_tool(agent, attrs)

      assert %{schema: ["function tools must have a parameters definition"]} =
               errors_on(changeset)
    end
  end

  describe "update_tool/2" do
    test "updates an existing tool" do
      agent = insert(:agent)
      {:ok, tool} = Agents.create_tool(agent, %{name: "test", type: "knowledge"})

      assert {:ok, updated} = Agents.update_tool(tool, %{description: "Updated desc"})
      assert updated.description == "Updated desc"
    end
  end

  describe "enable_tool/1" do
    test "enables a tool" do
      agent = insert(:agent)
      {:ok, tool} = Agents.create_tool(agent, %{name: "test", type: "knowledge", enabled: false})

      assert {:ok, enabled} = Agents.enable_tool(tool)
      assert enabled.enabled == true
    end
  end

  describe "disable_tool/1" do
    test "disables a tool" do
      agent = insert(:agent)
      {:ok, tool} = Agents.create_tool(agent, %{name: "test", type: "knowledge", enabled: true})

      assert {:ok, disabled} = Agents.disable_tool(tool)
      assert disabled.enabled == false
    end
  end

  describe "delete_tool/1" do
    test "deletes a tool" do
      agent = insert(:agent)
      {:ok, tool} = Agents.create_tool(agent, %{name: "test", type: "knowledge"})

      assert {:ok, %Tool{}} = Agents.delete_tool(tool)

      assert_raise Ecto.NoResultsError, fn ->
        Agents.get_tool!(tool.id)
      end
    end
  end

  describe "change_tool/2" do
    test "returns a changeset" do
      agent = insert(:agent)
      {:ok, tool} = Agents.create_tool(agent, %{name: "test", type: "knowledge"})

      changeset = Agents.change_tool(tool, %{name: "updated"})
      assert %Ecto.Changeset{} = changeset
    end
  end

  describe "tools_for_llm/1" do
    test "returns tools in LLM format" do
      agent = insert(:agent)

      {:ok, _tool} =
        Agents.create_tool(agent, %{
          name: "calculator",
          description: "Do math",
          type: "function",
          schema: %{"parameters" => %{"type" => "object"}},
          enabled: true
        })

      {:ok, _disabled} =
        Agents.create_tool(agent, %{
          name: "disabled_tool",
          type: "knowledge",
          enabled: false
        })

      result = Agents.tools_for_llm(agent)
      assert length(result) == 1

      [tool_def] = result
      assert tool_def.type == "function"
      assert tool_def.function.name == "calculator"
      assert tool_def.function.description == "Do math"
    end
  end
end
