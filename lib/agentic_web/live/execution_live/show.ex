defmodule AgenticWeb.ExecutionLive.Show do
  use AgenticWeb, :live_view

  alias Agentic.Executions

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    execution = Executions.get_execution_with_details!(id)

    if connected?(socket) do
      Executions.subscribe(execution.id)
    end

    {:ok,
     socket
     |> assign(:page_title, "Execution Details")
     |> assign(:execution, execution)}
  end

  @impl true
  def handle_info({:execution_updated, execution}, socket) do
    {:noreply, assign(socket, :execution, execution)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <div class="flex justify-between items-center mb-8">
        <div>
          <.link navigate={~p"/executions"} class="btn btn-ghost btn-sm mb-2">
            <.icon name="hero-arrow-left" class="w-4 h-4" /> Back
          </.link>
          <h1 class="text-3xl font-bold">Execution Details</h1>
          <p class="text-gray-500 font-mono text-sm"><%= @execution.id %></p>
        </div>
        <span class={"badge badge-lg #{status_badge_class(@execution.status)}"}>
          <%= @execution.status %>
        </span>
      </div>

      <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div class="card bg-base-100 shadow-xl">
          <div class="card-body">
            <h2 class="card-title">Summary</h2>
            <div class="space-y-4">
              <div>
                <label class="text-sm font-medium text-gray-500">Workflow</label>
                <p><%= @execution.workflow && @execution.workflow.name || "Unknown" %></p>
              </div>
              <div>
                <label class="text-sm font-medium text-gray-500">Trigger</label>
                <p><%= @execution.trigger && @execution.trigger.type || "Manual" %></p>
              </div>
              <div>
                <label class="text-sm font-medium text-gray-500">Started</label>
                <p><%= format_datetime(@execution.started_at) %></p>
              </div>
              <div>
                <label class="text-sm font-medium text-gray-500">Completed</label>
                <p><%= format_datetime(@execution.completed_at) %></p>
              </div>
              <%= if @execution.error do %>
                <div>
                  <label class="text-sm font-medium text-error">Error</label>
                  <pre class="bg-error/10 text-error p-2 rounded text-sm"><%= @execution.error %></pre>
                </div>
              <% end %>
            </div>
          </div>
        </div>

        <div class="card bg-base-100 shadow-xl">
          <div class="card-body">
            <h2 class="card-title">Trigger Data</h2>
            <pre class="bg-base-200 p-4 rounded text-sm overflow-auto max-h-64"><%= Jason.encode!(@execution.trigger_data || %{}, pretty: true) %></pre>
          </div>
        </div>

        <div class="card bg-base-100 shadow-xl col-span-full">
          <div class="card-body">
            <h2 class="card-title">Node Executions</h2>
            <div class="overflow-x-auto">
              <table class="table table-sm">
                <thead>
                  <tr>
                    <th>Node</th>
                    <th>Status</th>
                    <th>Started</th>
                    <th>Completed</th>
                  </tr>
                </thead>
                <tbody>
                  <%= for node_exec <- @execution.node_executions do %>
                    <tr>
                      <td><%= node_exec.node && node_exec.node.name || "Unknown" %></td>
                      <td>
                        <span class={"badge badge-sm #{status_badge_class(node_exec.status)}"}>
                          <%= node_exec.status %>
                        </span>
                      </td>
                      <td><%= format_time(node_exec.started_at) %></td>
                      <td><%= format_time(node_exec.completed_at) %></td>
                    </tr>
                  <% end %>
                </tbody>
              </table>

              <%= if @execution.node_executions == [] do %>
                <p class="text-center text-gray-500 py-4">No node executions</p>
              <% end %>
            </div>
          </div>
        </div>

        <%= if @execution.result do %>
          <div class="card bg-base-100 shadow-xl col-span-full">
            <div class="card-body">
              <h2 class="card-title">Result</h2>
              <pre class="bg-base-200 p-4 rounded text-sm overflow-auto max-h-64"><%= Jason.encode!(@execution.result, pretty: true) %></pre>
            </div>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  defp status_badge_class("completed"), do: "badge-success"
  defp status_badge_class("running"), do: "badge-warning"
  defp status_badge_class("pending"), do: "badge-info"
  defp status_badge_class("failed"), do: "badge-error"
  defp status_badge_class("skipped"), do: "badge-ghost"
  defp status_badge_class(_), do: "badge-ghost"

  defp format_datetime(nil), do: "-"

  defp format_datetime(datetime) do
    Calendar.strftime(datetime, "%b %d, %Y %H:%M:%S")
  end

  defp format_time(nil), do: "-"

  defp format_time(datetime) do
    Calendar.strftime(datetime, "%H:%M:%S")
  end
end
