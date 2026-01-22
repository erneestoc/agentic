defmodule AgenticWeb.WorkflowLive.Index do
  use AgenticWeb, :live_view

  alias Agentic.Workflows
  alias Agentic.Workflows.Workflow
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    # Get organization from current user
    org = Helpers.get_current_organization(socket)

    workflows = if org, do: Workflows.list_workflows(org), else: []

    {:ok,
     socket
     |> assign(:page_title, "Automations")
     |> assign(:organization, org)
     |> assign(:workflows, workflows)}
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

    {:noreply, assign(socket, :workflows, Workflows.list_workflows(socket.assigns.organization))}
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
          <p class="text-base-content/60 mt-1">Visual workflows that automate tasks and connect to external services</p>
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
                  <%= workflow.name %>
                  <span class={"badge #{status_badge_class(workflow.status)}"}>
                    <%= workflow.status %>
                  </span>
                </h2>
                <p class="text-sm text-gray-500"><%= workflow.description || "No description" %></p>
                <div class="text-xs text-gray-400">
                  Version <%= workflow.version %> • Updated <%= format_datetime(workflow.updated_at) %>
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
            <div class="col-span-full text-center py-12 text-gray-500">
              <p class="text-lg">No automations yet</p>
              <p class="text-sm">Create your first automation to get started</p>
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
