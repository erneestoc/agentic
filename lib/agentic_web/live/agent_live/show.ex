defmodule AgenticWeb.AgentLive.Show do
  use AgenticWeb, :live_view

  alias Agentic.Agents

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    agent = Agents.get_agent_with_config!(id)

    {:ok,
     socket
     |> assign(:page_title, agent.name)
     |> assign(:agent, agent)}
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
      </div>
    </div>
    """
  end
end
