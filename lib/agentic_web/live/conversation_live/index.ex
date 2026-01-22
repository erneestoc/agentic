defmodule AgenticWeb.ConversationLive.Index do
  use AgenticWeb, :live_view

  alias Agentic.Conversations
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    org = Helpers.get_current_organization(socket)
    conversations = if org, do: Conversations.list_conversations(org), else: []

    {:ok,
     socket
     |> assign(:page_title, "Conversations")
     |> assign(:organization, org)
     |> assign(:conversations, conversations)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <h1 class="text-3xl font-bold mb-8">Conversations</h1>

      <div class="overflow-x-auto">
        <table class="table table-zebra">
          <thead>
            <tr>
              <th>Channel</th>
              <th>External ID</th>
              <th>Status</th>
              <th>Last Activity</th>
              <th>Actions</th>
            </tr>
          </thead>
          <tbody>
            <%= for conv <- @conversations do %>
              <tr>
                <td><span class="badge"><%= conv.channel %></span></td>
                <td><%= conv.external_id || "-" %></td>
                <td>
                  <span class={"badge #{status_badge_class(conv.status)}"}>
                    <%= conv.status %>
                  </span>
                </td>
                <td><%= format_datetime(conv.last_activity_at) %></td>
                <td>
                  <.link navigate={~p"/conversations/#{conv}"} class="btn btn-ghost btn-xs">
                    View
                  </.link>
                </td>
              </tr>
            <% end %>
          </tbody>
        </table>
      </div>

      <%= if @conversations == [] do %>
        <div class="text-center py-12 text-gray-500">
          <p class="text-lg">No conversations yet</p>
        </div>
      <% end %>
    </div>
    """
  end

  defp status_badge_class("active"), do: "badge-success"
  defp status_badge_class("waiting_input"), do: "badge-warning"
  defp status_badge_class("completed"), do: "badge-info"
  defp status_badge_class("abandoned"), do: "badge-ghost"
  defp status_badge_class(_), do: "badge-ghost"

  defp format_datetime(nil), do: "Never"

  defp format_datetime(datetime) do
    Calendar.strftime(datetime, "%b %d, %Y %H:%M")
  end
end
