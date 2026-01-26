defmodule AgenticWeb.AgentLive.Show do
  use AgenticWeb, :live_view

  alias Agentic.Agents
  alias Agentic.Knowledge
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    org = Helpers.get_current_organization(socket)
    agent = Agents.get_agent_with_config!(id)

    all_ready_sources = if org, do: Knowledge.list_knowledge_sources(org, status: "ready"), else: []
    attached_ids = MapSet.new(agent.knowledge_sources, & &1.id)
    available = Enum.reject(all_ready_sources, fn s -> MapSet.member?(attached_ids, s.id) end)

    {:ok,
     socket
     |> assign(:page_title, agent.name)
     |> assign(:organization, org)
     |> assign(:agent, agent)
     |> assign(:available_knowledge_sources, available)}
  end

  @impl true
  def handle_event("attach-knowledge-source", %{"knowledge_source_id" => ""}, socket) do
    {:noreply, socket}
  end

  def handle_event("attach-knowledge-source", %{"knowledge_source_id" => source_id}, socket) do
    source = Knowledge.get_knowledge_source!(source_id, socket.assigns.organization)

    case Knowledge.attach_knowledge_source(socket.assigns.agent, source) do
      {:ok, _} ->
        {:noreply,
         socket
         |> reload_agent_and_sources()
         |> put_flash(:info, "Knowledge source attached")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not attach knowledge source")}
    end
  end

  def handle_event("detach-knowledge-source", %{"id" => source_id}, socket) do
    source = Knowledge.get_knowledge_source!(source_id, socket.assigns.organization)

    case Knowledge.detach_knowledge_source(socket.assigns.agent, source) do
      {:ok, _} ->
        {:noreply,
         socket
         |> reload_agent_and_sources()
         |> put_flash(:info, "Knowledge source detached")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not detach knowledge source")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <div class="flex justify-between items-center mb-8">
        <div>
          <.link navigate={~p"/agents"} class="btn btn-ghost btn-sm mb-2">
            <.icon name="hero-arrow-left" class="w-4 h-4" /> Back to Agents
          </.link>
          <h1 class="text-3xl font-bold"><%= @agent.name %></h1>
        </div>
        <.link patch={~p"/agents/#{@agent}/edit"} class="btn btn-primary">
          Edit Agent
        </.link>
      </div>

      <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div class="card bg-base-100 shadow-xl">
          <div class="card-body">
            <h2 class="card-title">Configuration</h2>
            <div class="space-y-4">
              <div>
                <label class="text-sm font-medium text-gray-500">Provider</label>
                <p><%= @agent.model_provider %></p>
              </div>
              <div>
                <label class="text-sm font-medium text-gray-500">Model</label>
                <p><%= @agent.model_name %></p>
              </div>
              <div>
                <label class="text-sm font-medium text-gray-500">Temperature</label>
                <p><%= @agent.temperature %></p>
              </div>
              <div>
                <label class="text-sm font-medium text-gray-500">Max Tokens</label>
                <p><%= @agent.max_tokens || "Default" %></p>
              </div>
              <div>
                <label class="text-sm font-medium text-gray-500">Status</label>
                <p>
                  <span class={"badge #{if @agent.enabled, do: "badge-success", else: "badge-ghost"}"}>
                    <%= if @agent.enabled, do: "Active", else: "Disabled" %>
                  </span>
                </p>
              </div>
            </div>
          </div>
        </div>

        <div class="card bg-base-100 shadow-xl">
          <div class="card-body">
            <h2 class="card-title">System Prompt</h2>
            <pre class="bg-base-200 p-4 rounded-lg text-sm whitespace-pre-wrap"><%= @agent.system_prompt || "No system prompt configured" %></pre>
          </div>
        </div>

        <div class="card bg-base-100 shadow-xl">
          <div class="card-body">
            <h2 class="card-title">Tools (<%= length(@agent.tools) %>)</h2>
            <%= if @agent.tools == [] do %>
              <p class="text-gray-500">No tools configured</p>
            <% else %>
              <ul class="space-y-2">
                <%= for tool <- @agent.tools do %>
                  <li class="p-2 bg-base-200 rounded">
                    <span class="font-medium"><%= tool.name %></span>
                    <span class={"badge badge-xs #{if tool.enabled, do: "badge-success", else: "badge-ghost"}"}>
                      <%= tool.type %>
                    </span>
                  </li>
                <% end %>
              </ul>
            <% end %>
          </div>
        </div>

        <div class="card bg-base-100 shadow-xl">
          <div class="card-body">
            <h2 class="card-title">Prompts (<%= length(@agent.prompts) %>)</h2>
            <%= if @agent.prompts == [] do %>
              <p class="text-gray-500">No prompts configured</p>
            <% else %>
              <ul class="space-y-2">
                <%= for prompt <- @agent.prompts do %>
                  <li class="p-2 bg-base-200 rounded">
                    <span class="font-medium"><%= prompt.name %></span>
                    <span class="badge badge-xs">v<%= prompt.version %></span>
                    <%= if prompt.is_active do %>
                      <span class="badge badge-xs badge-success">Active</span>
                    <% end %>
                  </li>
                <% end %>
              </ul>
            <% end %>
          </div>
        </div>

        <div class="card bg-base-100 shadow-xl lg:col-span-2">
          <div class="card-body">
            <h2 class="card-title">Knowledge Sources (<%= length(@agent.knowledge_sources) %>)</h2>
            <p class="text-sm text-base-content/60">
              Knowledge bases this assistant can search during conversations
            </p>

            <%= if Enum.empty?(@agent.knowledge_sources) do %>
              <p class="text-sm text-gray-500 mt-2">
                No knowledge sources attached. Attach knowledge sources to give this assistant access to your documents.
              </p>
            <% else %>
              <div class="space-y-2 mt-2">
                <%= for source <- @agent.knowledge_sources do %>
                  <div class="flex items-center justify-between p-3 bg-base-200 rounded-lg">
                    <div>
                      <span class="font-medium"><%= source.name %></span>
                      <span class="ml-2 text-sm text-base-content/60"><%= source.file_type %></span>
                      <span class="ml-2 badge badge-xs badge-success">ready</span>
                    </div>
                    <button
                      phx-click="detach-knowledge-source"
                      phx-value-id={source.id}
                      data-confirm="Remove this knowledge source from the assistant?"
                      class="btn btn-xs btn-ghost text-error"
                    >
                      Detach
                    </button>
                  </div>
                <% end %>
              </div>
            <% end %>

            <%= if Enum.any?(@available_knowledge_sources) do %>
              <form phx-submit="attach-knowledge-source" class="mt-4 flex items-end gap-2">
                <div class="flex-1">
                  <label class="label">
                    <span class="label-text">Add Knowledge Source</span>
                  </label>
                  <select name="knowledge_source_id" class="select select-bordered w-full">
                    <option value="">Select a knowledge source...</option>
                    <%= for source <- @available_knowledge_sources do %>
                      <option value={source.id}><%= source.name %> (<%= source.file_type %>)</option>
                    <% end %>
                  </select>
                </div>
                <button type="submit" class="btn btn-primary btn-sm">
                  Attach
                </button>
              </form>
            <% end %>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp reload_agent_and_sources(socket) do
    agent = Agents.get_agent_with_config!(socket.assigns.agent.id)
    org = socket.assigns.organization
    all_ready_sources = if org, do: Knowledge.list_knowledge_sources(org, status: "ready"), else: []
    attached_ids = MapSet.new(agent.knowledge_sources, & &1.id)
    available = Enum.reject(all_ready_sources, fn s -> MapSet.member?(attached_ids, s.id) end)

    socket
    |> assign(:agent, agent)
    |> assign(:available_knowledge_sources, available)
  end
end
