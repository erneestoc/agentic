defmodule AgenticWeb.WorkflowLive.Index do
  use AgenticWeb, :live_view

  alias Agentic.Workflows
  alias Agentic.Workflows.Workflow
  alias Agentic.Executions
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    org = Helpers.get_current_organization(socket)

    workflows = if org, do: Workflows.list_workflows(org), else: []
    execution_counts = if org, do: Executions.count_executions_by_workflow(org), else: %{}

    {:ok,
     socket
     |> assign(:page_title, "Automations")
     |> assign(:organization, org)
     |> assign(:workflows, workflows)
     |> assign(:execution_counts, execution_counts)}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    socket
    |> assign(:page_title, "Edit Automation")
    |> assign(:workflow, Workflows.get_workflow!(id))
  end

  defp apply_action(socket, :new, _params) do
    socket
    |> assign(:page_title, "New Automation")
    |> assign(:workflow, %Workflow{})
  end

  defp apply_action(socket, :index, _params) do
    socket
    |> assign(:page_title, "Automations")
    |> assign(:workflow, nil)
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    workflow = Workflows.get_workflow!(id)
    {:ok, _} = Workflows.delete_workflow(workflow)
    org = socket.assigns.organization

    {:noreply,
     socket
     |> assign(:workflows, Workflows.list_workflows(org))
     |> assign(:execution_counts, Executions.count_executions_by_workflow(org))}
  end

  @impl true
  def handle_info({AgenticWeb.WorkflowLive.FormComponent, {:saved, workflow}}, socket) do
    {:noreply,
     socket
     |> assign(:workflows, Workflows.list_workflows(socket.assigns.organization))
     |> push_navigate(to: ~p"/workflows/#{workflow}/builder")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <div class="flex justify-between items-center mb-8">
        <div>
          <h1 class="text-3xl font-bold">Automations</h1>
          <p class="text-base-content/60 mt-1">
            Visual workflows that automate tasks and connect to external services
          </p>
        </div>
        <.link patch={~p"/workflows/new"} class="btn btn-primary">
          New Automation
        </.link>
      </div>

      <%= if @organization == nil do %>
        <div class="alert alert-warning">
          <span>Please create an organization first to manage automations.</span>
        </div>
      <% else %>
        <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
          <%= for workflow <- @workflows do %>
            <div class="card bg-base-100 shadow-xl">
              <div class="card-body">
                <h2 class="card-title">
                  {workflow.name}
                  <span class={"badge #{status_badge_class(workflow.status)}"}>
                    {workflow.status}
                  </span>
                </h2>
                <p class="text-sm text-gray-500">{workflow.description || "No description"}</p>
                <div class="flex items-center gap-2 text-xs text-gray-400">
                  <span>Version {workflow.version}</span>
                  <span>•</span>
                  <span>Updated {format_datetime(workflow.updated_at)}</span>
                  <%= if exec_count = Map.get(@execution_counts, workflow.id) do %>
                    <span>•</span>
                    <span class="inline-flex items-center gap-1">
                      <.icon name="hero-play" class="w-3 h-3" />
                      {exec_count} runs
                    </span>
                  <% end %>
                </div>
                <div class="card-actions justify-end mt-4">
                  <.link navigate={~p"/workflows/#{workflow}/builder"} class="btn btn-sm btn-primary">
                    Open Builder
                  </.link>
                  <.link patch={~p"/workflows/#{workflow}/edit"} class="btn btn-sm btn-ghost">
                    Edit
                  </.link>
                  <button
                    phx-click="delete"
                    phx-value-id={workflow.id}
                    data-confirm="Are you sure you want to delete this automation?"
                    class="btn btn-sm btn-ghost text-error"
                  >
                    Delete
                  </button>
                </div>
              </div>
            </div>
          <% end %>

          <%= if @workflows == [] do %>
            <div class="col-span-full flex flex-col items-center justify-center py-16">
              <div class="w-16 h-16 rounded-full bg-primary/10 flex items-center justify-center mb-4">
                <.icon name="hero-bolt" class="w-8 h-8 text-primary" />
              </div>
              <h3 class="text-lg font-semibold mb-1">No automations yet</h3>
              <p class="text-base-content/60 text-sm mb-4 text-center max-w-sm">
                Create your first automation to start building powerful workflows
              </p>
              <div class="flex gap-2">
                <.link patch={~p"/workflows/new"} class="btn btn-primary btn-sm">
                  <.icon name="hero-plus" class="w-4 h-4" /> Create Automation
                </.link>
                <.link navigate={~p"/templates"} class="btn btn-ghost btn-sm">
                  Browse Templates
                </.link>
              </div>
            </div>
          <% end %>
        </div>
      <% end %>

      <.modal
        :if={@live_action in [:new, :edit]}
        id="workflow-modal"
        show
        on_cancel={JS.patch(~p"/workflows")}
      >
        <.live_component
          module={AgenticWeb.WorkflowLive.FormComponent}
          id={@workflow.id || :new}
          title={@page_title}
          action={@live_action}
          workflow={@workflow}
          organization={@organization}
          patch={~p"/workflows"}
        />
      </.modal>
    </div>
    """
  end

  defp status_badge_class("active"), do: "badge-success"
  defp status_badge_class("draft"), do: "badge-warning"
  defp status_badge_class("paused"), do: "badge-info"
  defp status_badge_class("archived"), do: "badge-ghost"
  defp status_badge_class(_), do: "badge-ghost"

  defp format_datetime(nil), do: "Never"

  defp format_datetime(datetime) do
    Calendar.strftime(datetime, "%b %d, %Y %H:%M")
  end
end
