defmodule AgenticWeb.DashboardLive.Index do
  use AgenticWeb, :live_view

  alias Agentic.Workflows
  alias Agentic.Agents
  alias Agentic.Conversations
  alias Agentic.Executions
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    org = Helpers.get_current_organization(socket)

    if org do
      stats = get_stats(org)

      {:ok,
       socket
       |> assign(:page_title, "Dashboard")
       |> assign(:organization, org)
       |> assign(:stats, stats)}
    else
      {:ok,
       socket
       |> assign(:page_title, "Dashboard")
       |> assign(:organization, nil)
       |> assign(:stats, nil)}
    end
  end

  defp get_stats(org) do
    %{
      workflows: length(Workflows.list_workflows(org)),
      agents: length(Agents.list_agents(org)),
      conversations: length(Conversations.list_conversations(org, limit: 1000)),
      executions: Executions.get_execution_stats(org)
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <h1 class="text-3xl font-bold mb-8">Dashboard</h1>

      <%= if @organization == nil do %>
        <div class="alert alert-warning">
          <span>Welcome! Create an organization to get started.</span>
        </div>
        <div class="mt-4">
          <.link navigate={~p"/users/settings"} class="btn btn-primary">
            Go to Settings
          </.link>
        </div>
      <% else %>
        <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6 mb-8">
          <div class="stat bg-base-100 rounded-lg shadow">
            <div class="stat-figure text-primary">
              <.icon name="hero-bolt" class="w-8 h-8" />
            </div>
            <div class="stat-title">Automations</div>
            <div class="stat-value text-primary"><%= @stats.workflows %></div>
          </div>

          <div class="stat bg-base-100 rounded-lg shadow">
            <div class="stat-figure text-secondary">
              <.icon name="hero-sparkles" class="w-8 h-8" />
            </div>
            <div class="stat-title">Assistants</div>
            <div class="stat-value text-secondary"><%= @stats.agents %></div>
          </div>

          <div class="stat bg-base-100 rounded-lg shadow">
            <div class="stat-figure text-accent">
              <.icon name="hero-chat-bubble-left-right" class="w-8 h-8" />
            </div>
            <div class="stat-title">Conversations</div>
            <div class="stat-value text-accent"><%= @stats.conversations %></div>
          </div>

          <div class="stat bg-base-100 rounded-lg shadow">
            <div class="stat-figure text-info">
              <.icon name="hero-play" class="w-8 h-8" />
            </div>
            <div class="stat-title">Executions (7d)</div>
            <div class="stat-value text-info"><%= @stats.executions.total %></div>
            <div class="stat-desc">
              <span class="text-success"><%= @stats.executions.completed %> completed</span> •
              <span class="text-error"><%= @stats.executions.failed %> failed</span>
            </div>
          </div>
        </div>

        <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <div class="card bg-base-100 shadow-xl">
            <div class="card-body">
              <h2 class="card-title">Quick Actions</h2>
              <div class="flex flex-wrap gap-2 mt-4">
                <.link navigate={~p"/workflows/new"} class="btn btn-primary btn-sm">
                  <.icon name="hero-plus" class="w-4 h-4" /> New Automation
                </.link>
                <.link navigate={~p"/agents/new"} class="btn btn-secondary btn-sm">
                  <.icon name="hero-plus" class="w-4 h-4" /> New Assistant
                </.link>
                <.link navigate={~p"/integrations/new"} class="btn btn-accent btn-sm">
                  <.icon name="hero-plus" class="w-4 h-4" /> New Connection
                </.link>
              </div>
            </div>
          </div>

          <div class="card bg-base-100 shadow-xl">
            <div class="card-body">
              <h2 class="card-title">Organization</h2>
              <p class="text-lg font-semibold"><%= @organization.name %></p>
              <p class="text-sm text-gray-500">Slug: <%= @organization.slug %></p>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end
end
