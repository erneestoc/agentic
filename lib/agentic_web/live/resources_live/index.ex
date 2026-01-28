defmodule AgenticWeb.ResourcesLive.Index do
  use AgenticWeb, :live_view

  alias Agentic.Executions
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    org = Helpers.get_current_organization(socket)

    # Calculate usage stats
    stats =
      if org do
        calculate_usage_stats(org)
      else
        default_stats()
      end

    {:ok,
     socket
     |> assign(:page_title, "Resources")
     |> assign(:organization, org)
     |> assign(:stats, stats)}
  end

  defp calculate_usage_stats(org) do
    executions = Executions.list_executions(org)

    total_executions = length(executions)
    completed = Enum.count(executions, &(&1.status == "completed"))
    failed = Enum.count(executions, &(&1.status == "failed"))
    running = Enum.count(executions, &(&1.status == "running"))

    # Calculate executions by day for the last 7 days
    now = DateTime.utc_now()
    seven_days_ago = DateTime.add(now, -7 * 24 * 60 * 60)

    recent_executions =
      Enum.filter(executions, fn exec ->
        exec.inserted_at && DateTime.compare(exec.inserted_at, seven_days_ago) == :gt
      end)

    by_day =
      Enum.group_by(recent_executions, fn exec ->
        exec.inserted_at |> DateTime.to_date() |> Date.to_string()
      end)

    %{
      total_executions: total_executions,
      completed: completed,
      failed: failed,
      running: running,
      success_rate:
        if(total_executions > 0, do: Float.round(completed / total_executions * 100, 1), else: 0),
      executions_by_day: by_day,
      recent_count: length(recent_executions)
    }
  end

  defp default_stats do
    %{
      total_executions: 0,
      completed: 0,
      failed: 0,
      running: 0,
      success_rate: 0,
      executions_by_day: %{},
      recent_count: 0
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="p-8">
      <div class="mb-8">
        <h1 class="text-3xl font-bold">Resources & Usage</h1>
        <p class="text-base-content/60 mt-1">Monitor your workflow executions and resource usage</p>
      </div>
      
    <!-- Stats cards -->
      <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6 mb-8">
        <div class="stat bg-base-100 rounded-box shadow">
          <div class="stat-figure text-primary">
            <svg
              xmlns="http://www.w3.org/2000/svg"
              class="h-8 w-8"
              fill="none"
              viewBox="0 0 24 24"
              stroke="currentColor"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                stroke-width="2"
                d="M13 10V3L4 14h7v7l9-11h-7z"
              />
            </svg>
          </div>
          <div class="stat-title">Total Executions</div>
          <div class="stat-value text-primary">{@stats.total_executions}</div>
          <div class="stat-desc">{@stats.recent_count} in last 7 days</div>
        </div>

        <div class="stat bg-base-100 rounded-box shadow">
          <div class="stat-figure text-success">
            <svg
              xmlns="http://www.w3.org/2000/svg"
              class="h-8 w-8"
              fill="none"
              viewBox="0 0 24 24"
              stroke="currentColor"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                stroke-width="2"
                d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"
              />
            </svg>
          </div>
          <div class="stat-title">Completed</div>
          <div class="stat-value text-success">{@stats.completed}</div>
          <div class="stat-desc">{@stats.success_rate}% success rate</div>
        </div>

        <div class="stat bg-base-100 rounded-box shadow">
          <div class="stat-figure text-error">
            <svg
              xmlns="http://www.w3.org/2000/svg"
              class="h-8 w-8"
              fill="none"
              viewBox="0 0 24 24"
              stroke="currentColor"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                stroke-width="2"
                d="M12 8v4m0 4h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z"
              />
            </svg>
          </div>
          <div class="stat-title">Failed</div>
          <div class="stat-value text-error">{@stats.failed}</div>
          <div class="stat-desc">Requires attention</div>
        </div>

        <div class="stat bg-base-100 rounded-box shadow">
          <div class="stat-figure text-warning">
            <svg
              xmlns="http://www.w3.org/2000/svg"
              class="h-8 w-8"
              fill="none"
              viewBox="0 0 24 24"
              stroke="currentColor"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                stroke-width="2"
                d="M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z"
              />
            </svg>
          </div>
          <div class="stat-title">Running</div>
          <div class="stat-value text-warning">{@stats.running}</div>
          <div class="stat-desc">Currently active</div>
        </div>
      </div>
      
    <!-- Usage details -->
      <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <!-- Recent activity -->
        <div class="card bg-base-100 shadow">
          <div class="card-body">
            <h2 class="card-title">Recent Activity</h2>
            <%= if @stats.executions_by_day == %{} do %>
              <div class="text-center py-8 text-base-content/60">
                <p>No executions in the last 7 days</p>
              </div>
            <% else %>
              <div class="overflow-x-auto">
                <table class="table table-sm">
                  <thead>
                    <tr>
                      <th>Date</th>
                      <th>Executions</th>
                    </tr>
                  </thead>
                  <tbody>
                    <%= for {date, execs} <- Enum.sort(@stats.executions_by_day, :desc) do %>
                      <tr>
                        <td>{date}</td>
                        <td>{length(execs)}</td>
                      </tr>
                    <% end %>
                  </tbody>
                </table>
              </div>
            <% end %>
          </div>
        </div>
        
    <!-- Quick links -->
        <div class="card bg-base-100 shadow">
          <div class="card-body">
            <h2 class="card-title">Quick Actions</h2>
            <div class="space-y-2">
              <.link navigate={~p"/executions"} class="btn btn-block btn-outline justify-start">
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  class="h-5 w-5"
                  fill="none"
                  viewBox="0 0 24 24"
                  stroke="currentColor"
                >
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="2"
                    d="M14.752 11.168l-3.197-2.132A1 1 0 0010 9.87v4.263a1 1 0 001.555.832l3.197-2.132a1 1 0 000-1.664z"
                  />
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="2"
                    d="M21 12a9 9 0 11-18 0 9 9 0 0118 0z"
                  />
                </svg>
                View All Executions
              </.link>
              <.link navigate={~p"/workflows"} class="btn btn-block btn-outline justify-start">
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  class="h-5 w-5"
                  fill="none"
                  viewBox="0 0 24 24"
                  stroke="currentColor"
                >
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="2"
                    d="M13 10V3L4 14h7v7l9-11h-7z"
                  />
                </svg>
                Manage Automations
              </.link>
              <.link navigate={~p"/integrations"} class="btn btn-block btn-outline justify-start">
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  class="h-5 w-5"
                  fill="none"
                  viewBox="0 0 24 24"
                  stroke="currentColor"
                >
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="2"
                    d="M13.828 10.172a4 4 0 00-5.656 0l-4 4a4 4 0 105.656 5.656l1.102-1.101m-.758-4.899a4 4 0 005.656 0l4-4a4 4 0 00-5.656-5.656l-1.1 1.1"
                  />
                </svg>
                Configure Connections
              </.link>
            </div>
          </div>
        </div>
      </div>
      
    <!-- Plan info -->
      <div class="card bg-gradient-to-r from-primary to-secondary text-primary-content mt-8">
        <div class="card-body">
          <div class="flex items-center justify-between">
            <div>
              <h2 class="card-title">Free Plan</h2>
              <p class="opacity-80">
                You're on the free tier. Upgrade for more executions and features.
              </p>
            </div>
            <button class="btn btn-ghost border border-primary-content/30">
              Upgrade Plan
            </button>
          </div>
        </div>
      </div>
    </div>
    """
  end
end
