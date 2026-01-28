defmodule AgenticWeb.AgentLive.Index do
  use AgenticWeb, :live_view

  alias Agentic.Agents
  alias Agentic.Agents.Agent
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    org = Helpers.get_current_organization(socket)
    agents = if org, do: Agents.list_agents(org), else: []

    {:ok,
     socket
     |> assign(:page_title, "Assistants")
     |> assign(:organization, org)
     |> assign(:agents, agents)}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    socket
    |> assign(:page_title, "Edit Assistant")
    |> assign(:agent, Agents.get_agent!(id))
  end

  defp apply_action(socket, :new, _params) do
    socket
    |> assign(:page_title, "New Assistant")
    |> assign(:agent, %Agent{})
  end

  defp apply_action(socket, :index, _params) do
    socket
    |> assign(:page_title, "Assistants")
    |> assign(:agent, nil)
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    agent = Agents.get_agent!(id)
    {:ok, _} = Agents.delete_agent(agent)

    {:noreply, assign(socket, :agents, Agents.list_agents(socket.assigns.organization))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <div class="flex justify-between items-center mb-8">
        <div>
          <h1 class="text-3xl font-bold">Assistants</h1>
          <p class="text-base-content/60 mt-1">
            AI-powered assistants that can chat, answer questions, and use tools
          </p>
        </div>
        <.link patch={~p"/agents/new"} class="btn btn-primary">
          New Assistant
        </.link>
      </div>

      <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
        <%= for agent <- @agents do %>
          <div class="card bg-base-100 shadow-xl">
            <div class="card-body">
              <h2 class="card-title">
                {agent.name}
                <span class={"badge #{if agent.enabled, do: "badge-success", else: "badge-ghost"}"}>
                  {if agent.enabled, do: "Active", else: "Disabled"}
                </span>
              </h2>
              <p class="text-sm text-gray-500">{agent.description || "No description"}</p>
              <div class="text-xs text-gray-400">
                {agent.model_provider} / {agent.model_name}
              </div>
              <div class="card-actions justify-end mt-4">
                <.link navigate={~p"/agents/#{agent}"} class="btn btn-sm btn-primary">
                  View
                </.link>
                <.link patch={~p"/agents/#{agent}/edit"} class="btn btn-sm btn-ghost">
                  Edit
                </.link>
                <button
                  phx-click="delete"
                  phx-value-id={agent.id}
                  data-confirm="Are you sure?"
                  class="btn btn-sm btn-ghost text-error"
                >
                  Delete
                </button>
              </div>
            </div>
          </div>
        <% end %>

        <%= if @agents == [] do %>
          <div class="col-span-full flex flex-col items-center justify-center py-16">
            <div class="w-16 h-16 rounded-full bg-secondary/10 flex items-center justify-center mb-4">
              <.icon name="hero-sparkles" class="w-8 h-8 text-secondary" />
            </div>
            <h3 class="text-lg font-semibold mb-1">No assistants yet</h3>
            <p class="text-base-content/60 text-sm mb-4 text-center max-w-sm">
              Create AI-powered assistants that can chat, answer questions, and use tools
            </p>
            <.link patch={~p"/agents/new"} class="btn btn-primary btn-sm">
              <.icon name="hero-plus" class="w-4 h-4" /> Create Assistant
            </.link>
          </div>
        <% end %>
      </div>

      <.modal
        :if={@live_action in [:new, :edit]}
        id="agent-modal"
        show
        on_cancel={JS.patch(~p"/agents")}
      >
        <.live_component
          module={AgenticWeb.AgentLive.FormComponent}
          id={@agent.id || :new}
          title={@page_title}
          action={@live_action}
          agent={@agent}
          organization={@organization}
          patch={~p"/agents"}
        />
      </.modal>
    </div>
    """
  end
end
