defmodule Agentic.Agents do
  @moduledoc """
  The Agents context manages AI agent configurations,
  prompts, and tools.
  """

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.Agents.{Agent, Prompt, Tool}
  alias Agentic.Accounts.Organization

  ## Agents

  @doc """
  Lists all agents for an organization.
  """
  def list_agents(%Organization{} = org) do
    Agent
    |> where([a], a.organization_id == ^org.id)
    |> order_by([a], asc: a.name)
    |> Repo.all()
  end

  @doc """
  Lists enabled agents for an organization.
  """
  def list_enabled_agents(%Organization{} = org) do
    Agent
    |> where([a], a.organization_id == ^org.id and a.enabled == true)
    |> order_by([a], asc: a.name)
    |> Repo.all()
  end

  @doc """
  Gets a single agent.

  Raises `Ecto.NoResultsError` if the Agent does not exist.
  """
  def get_agent!(id), do: Repo.get!(Agent, id)

  @doc """
  Gets an agent with all associations preloaded.
  """
  def get_agent_with_config!(id) do
    Agent
    |> preload([:prompts, :tools, :credential, :knowledge_sources])
    |> Repo.get!(id)
  end

  @doc """
  Creates an agent.
  """
  def create_agent(%Organization{} = org, attrs) do
    %Agent{organization_id: org.id}
    |> Agent.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates an agent.
  """
  def update_agent(%Agent{} = agent, attrs) do
    agent
    |> Agent.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Enables an agent.
  """
  def enable_agent(%Agent{} = agent) do
    update_agent(agent, %{enabled: true})
  end

  @doc """
  Disables an agent.
  """
  def disable_agent(%Agent{} = agent) do
    update_agent(agent, %{enabled: false})
  end

  @doc """
  Deletes an agent.
  """
  def delete_agent(%Agent{} = agent) do
    Repo.delete(agent)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking agent changes.
  """
  def change_agent(%Agent{} = agent, attrs \\ %{}) do
    Agent.changeset(agent, attrs)
  end

  ## Prompts

  @doc """
  Lists all prompts for an agent.
  """
  def list_prompts(%Agent{} = agent) do
    Prompt
    |> where([p], p.agent_id == ^agent.id)
    |> order_by([p], desc: p.version)
    |> Repo.all()
  end

  @doc """
  Gets the active prompt for an agent by name.
  """
  def get_active_prompt(%Agent{} = agent, name) do
    Prompt
    |> where([p], p.agent_id == ^agent.id and p.name == ^name and p.is_active == true)
    |> order_by([p], desc: p.version)
    |> limit(1)
    |> Repo.one()
  end

  @doc """
  Gets a single prompt.
  """
  def get_prompt!(id), do: Repo.get!(Prompt, id)

  @doc """
  Creates a prompt.
  """
  def create_prompt(%Agent{} = agent, attrs) do
    %Prompt{agent_id: agent.id}
    |> Prompt.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Creates a new version of a prompt.
  """
  def create_prompt_version(%Prompt{} = prompt, attrs) do
    new_version = prompt.version + 1

    attrs =
      attrs
      |> Map.put(:name, prompt.name)
      |> Map.put(:version, new_version)

    %Prompt{agent_id: prompt.agent_id}
    |> Prompt.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a prompt.
  """
  def update_prompt(%Prompt{} = prompt, attrs) do
    prompt
    |> Prompt.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Activates a prompt (and deactivates other versions with the same name).
  """
  def activate_prompt(%Prompt{} = prompt) do
    Repo.transact(fn ->
      # Deactivate other versions
      Prompt
      |> where(
        [p],
        p.agent_id == ^prompt.agent_id and p.name == ^prompt.name and p.id != ^prompt.id
      )
      |> Repo.update_all(set: [is_active: false])

      # Activate this version
      update_prompt(prompt, %{is_active: true})
    end)
  end

  @doc """
  Deletes a prompt.
  """
  def delete_prompt(%Prompt{} = prompt) do
    Repo.delete(prompt)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking prompt changes.
  """
  def change_prompt(%Prompt{} = prompt, attrs \\ %{}) do
    Prompt.changeset(prompt, attrs)
  end

  ## Tools

  @doc """
  Lists all tools for an agent.
  """
  def list_tools(%Agent{} = agent) do
    Tool
    |> where([t], t.agent_id == ^agent.id)
    |> order_by([t], asc: t.name)
    |> Repo.all()
  end

  @doc """
  Lists enabled tools for an agent.
  """
  def list_enabled_tools(%Agent{} = agent) do
    Tool
    |> where([t], t.agent_id == ^agent.id and t.enabled == true)
    |> order_by([t], asc: t.name)
    |> Repo.all()
  end

  @doc """
  Gets a single tool.
  """
  def get_tool!(id), do: Repo.get!(Tool, id)

  @doc """
  Gets a tool by name for an agent.
  """
  def get_tool_by_name(%Agent{} = agent, name) do
    Repo.get_by(Tool, agent_id: agent.id, name: name)
  end

  @doc """
  Creates a tool.
  """
  def create_tool(%Agent{} = agent, attrs) do
    %Tool{agent_id: agent.id}
    |> Tool.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a tool.
  """
  def update_tool(%Tool{} = tool, attrs) do
    tool
    |> Tool.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Enables a tool.
  """
  def enable_tool(%Tool{} = tool) do
    update_tool(tool, %{enabled: true})
  end

  @doc """
  Disables a tool.
  """
  def disable_tool(%Tool{} = tool) do
    update_tool(tool, %{enabled: false})
  end

  @doc """
  Deletes a tool.
  """
  def delete_tool(%Tool{} = tool) do
    Repo.delete(tool)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking tool changes.
  """
  def change_tool(%Tool{} = tool, attrs \\ %{}) do
    Tool.changeset(tool, attrs)
  end

  @doc """
  Returns tools in the format expected by LLM APIs.
  """
  def tools_for_llm(%Agent{} = agent) do
    agent
    |> list_enabled_tools()
    |> Enum.map(&Tool.to_llm_format/1)
  end
end
