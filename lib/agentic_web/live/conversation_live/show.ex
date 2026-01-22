defmodule AgenticWeb.ConversationLive.Show do
  use AgenticWeb, :live_view

  alias Agentic.Conversations

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    conversation = Conversations.get_conversation_with_messages!(id)

    if connected?(socket) do
      Conversations.subscribe(conversation.id)
    end

    {:ok,
     socket
     |> assign(:page_title, "Conversation")
     |> assign(:conversation, conversation)
     |> assign(:messages, conversation.messages)}
  end

  @impl true
  def handle_info({:new_message, message}, socket) do
    messages = socket.assigns.messages ++ [message]
    {:noreply, assign(socket, :messages, messages)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <div class="flex justify-between items-center mb-8">
        <div>
          <.link navigate={~p"/conversations"} class="btn btn-ghost btn-sm mb-2">
            <.icon name="hero-arrow-left" class="w-4 h-4" /> Back
          </.link>
          <h1 class="text-3xl font-bold">Conversation</h1>
          <p class="text-gray-500">
            <%= @conversation.channel %> •
            <%= @conversation.external_id || "No external ID" %>
          </p>
        </div>
        <span class={"badge #{status_badge_class(@conversation.status)}"}>
          <%= @conversation.status %>
        </span>
      </div>

      <div class="card bg-base-100 shadow-xl">
        <div class="card-body">
          <h2 class="card-title">Messages</h2>
          <div class="space-y-4 max-h-[500px] overflow-y-auto">
            <%= for message <- @messages do %>
              <div class={"chat #{if message.role == "user", do: "chat-end", else: "chat-start"}"}>
                <div class="chat-header">
                  <%= String.capitalize(message.role) %>
                </div>
                <div class={"chat-bubble #{role_bubble_class(message.role)}"}>
                  <%= message.content || "[No content]" %>
                </div>
                <div class="chat-footer opacity-50 text-xs">
                  <%= format_datetime(message.inserted_at) %>
                </div>
              </div>
            <% end %>

            <%= if @messages == [] do %>
              <p class="text-center text-gray-500 py-8">No messages yet</p>
            <% end %>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp status_badge_class("active"), do: "badge-success"
  defp status_badge_class("waiting_input"), do: "badge-warning"
  defp status_badge_class("completed"), do: "badge-info"
  defp status_badge_class(_), do: "badge-ghost"

  defp role_bubble_class("user"), do: "chat-bubble-primary"
  defp role_bubble_class("assistant"), do: "chat-bubble-secondary"
  defp role_bubble_class("system"), do: "chat-bubble-accent"
  defp role_bubble_class(_), do: ""

  defp format_datetime(datetime) do
    Calendar.strftime(datetime, "%H:%M:%S")
  end
end
