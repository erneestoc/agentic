defmodule AgenticWeb.ExecutionLive.Index do
  use AgenticWeb, :live_view

  alias Agentic.Executions
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    org = Helpers.get_current_organization(socket)
    executions = if org, do: Executions.list_executions(org), else: []

    {:ok,
     socket
     |> assign(:page_title, "Executions")
     |> assign(:organization, org)
     |> assign(:executions, executions)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <h1 class="text-3xl font-bold mb-8">Workflow Executions</h1>

      <div class="overflow-x-auto">
        <table class="table table-zebra">
          <thead>
            <tr>
              <th>ID</th>
              <th>Workflow</th>
              <th>Status</th>
              <th>Started</th>
              <th>Completed</th>
              <th>Actions</th>
            </tr>
          </thead>
          <tbody>
            <%= for exec <- @executions do %>
              <tr>
                <td class="font-mono text-xs">{String.slice(exec.id, 0, 8)}...</td>
                <td>{(exec.workflow_id && String.slice(exec.workflow_id, 0, 8)) || "-"}</td>
                <td>
                  <span class={"badge #{status_badge_class(exec.status)}"}>
                    {exec.status}
                  </span>
                </td>
                <td>{format_datetime(exec.started_at)}</td>
                <td>{format_datetime(exec.completed_at)}</td>
                <td>
                  <.link navigate={~p"/executions/#{exec}"} class="btn btn-ghost btn-xs">
                    View
                  </.link>
                </td>
              </tr>
            <% end %>
          </tbody>
        </table>
      </div>

      <%= if @executions == [] do %>
        <div class="flex flex-col items-center justify-center py-16">
          <div class="w-16 h-16 rounded-full bg-info/10 flex items-center justify-center mb-4">
            <.icon name="hero-play" class="w-8 h-8 text-info" />
          </div>
          <h3 class="text-lg font-semibold mb-1">No executions yet</h3>
          <p class="text-base-content/60 text-sm mb-4 text-center max-w-sm">
            Trigger a workflow to see execution history here
          </p>
          <.link navigate={~p"/workflows"} class="btn btn-primary btn-sm">
            <.icon name="hero-bolt" class="w-4 h-4" /> Go to Automations
          </.link>
        </div>
      <% end %>
    </div>
    """
  end

  defp status_badge_class("completed"), do: "badge-success"
  defp status_badge_class("running"), do: "badge-warning"
  defp status_badge_class("pending"), do: "badge-info"
  defp status_badge_class("failed"), do: "badge-error"
  defp status_badge_class(_), do: "badge-ghost"

  defp format_datetime(nil), do: "-"

  defp format_datetime(datetime) do
    Calendar.strftime(datetime, "%b %d %H:%M:%S")
  end
end
