defmodule AgenticWeb.IntegrationLive.Show do
  use AgenticWeb, :live_view

  alias Agentic.Integrations

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    integration = Integrations.get_integration!(id)

    {:ok,
     socket
     |> assign(:page_title, integration.name)
     |> assign(:integration, integration)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <div class="flex justify-between items-center mb-8">
        <div>
          <.link navigate={~p"/integrations"} class="btn btn-ghost btn-sm mb-2">
            <.icon name="hero-arrow-left" class="w-4 h-4" /> Back
          </.link>
          <h1 class="text-3xl font-bold"><%= @integration.name %></h1>
        </div>
        <span class={"badge badge-lg #{status_badge_class(@integration.status)}"}>
          <%= @integration.status %>
        </span>
      </div>

      <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div class="card bg-base-100 shadow-xl">
          <div class="card-body">
            <h2 class="card-title">Configuration</h2>
            <div class="space-y-4">
              <div>
                <label class="text-sm font-medium text-gray-500">Type</label>
                <p><%= @integration.type %></p>
              </div>
              <div>
                <label class="text-sm font-medium text-gray-500">Webhook URL</label>
                <code class="block bg-base-200 p-2 rounded text-sm">
                  <%= webhook_url(@integration) %>
                </code>
              </div>
              <div>
                <label class="text-sm font-medium text-gray-500">Last Synced</label>
                <p><%= format_datetime(@integration.last_synced_at) %></p>
              </div>
            </div>
          </div>
        </div>

        <div class="card bg-base-100 shadow-xl">
          <div class="card-body">
            <h2 class="card-title">Actions</h2>
            <div class="space-y-2">
              <%= if @integration.status == "inactive" do %>
                <button class="btn btn-success w-full">Activate</button>
              <% else %>
                <button class="btn btn-warning w-full">Deactivate</button>
              <% end %>
              <button class="btn btn-error btn-outline w-full">Delete Integration</button>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp status_badge_class("active"), do: "badge-success"
  defp status_badge_class("inactive"), do: "badge-ghost"
  defp status_badge_class("error"), do: "badge-error"
  defp status_badge_class(_), do: "badge-ghost"

  defp webhook_url(integration) do
    "/api/webhooks/#{integration.webhook_token}"
  end

  defp format_datetime(nil), do: "Never"

  defp format_datetime(datetime) do
    Calendar.strftime(datetime, "%b %d, %Y %H:%M")
  end
end
