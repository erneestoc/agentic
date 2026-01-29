defmodule AgenticWeb.WorkflowLive.ChatPanelComponent do
  @moduledoc """
  Slide-out chat panel component for the workflow editor.

  Allows users to continue modifying workflows via natural language
  after initial creation. The chat history is linked to the workflow
  via an NLBuilder session.
  """
  use AgenticWeb, :live_component

  alias Agentic.NLBuilder
  alias Agentic.Conversations

  @impl true
  def mount(socket) do
    {:ok,
     socket
     |> assign(:messages, [])
     |> assign(:input, "")
     |> assign(:streaming, false)
     |> assign(:session, nil)
     |> assign(:loaded, false)}
  end

  @impl true
  def update(%{workflow: workflow, organization: org, user: user} = assigns, socket) do
    socket = assign(socket, assigns)

    # Load or create session on first update
    if !socket.assigns.loaded do
      socket = load_or_create_session(socket, workflow, org, user)
      {:ok, assign(socket, :loaded, true)}
    else
      {:ok, socket}
    end
  end

  # Handle response updates from parent
  def update(%{response: response}, socket) when is_binary(response) do
    {:ok, add_response(socket, response)}
  end

  def update(assigns, socket) do
    {:ok, assign(socket, assigns)}
  end

  defp load_or_create_session(socket, workflow, org, user) do
    # Check for existing session linked to this workflow
    case find_existing_session(org, workflow) do
      nil ->
        # Create new session for this workflow
        {:ok, session} = NLBuilder.create_session(org, user, %{workflow_id: workflow.id})

        welcome = %{
          role: "assistant",
          content: "I can help you modify this workflow. What would you like to change?\n\nYou can say things like:\n- \"Add error handling\"\n- \"Connect a Slack notification at the end\"\n- \"Change the trigger to a schedule\"",
          id: Ecto.UUID.generate(),
          inserted_at: DateTime.utc_now()
        }

        socket
        |> assign(:session, session)
        |> assign(:messages, [welcome])

      session ->
        # Load existing conversation
        conversation = Conversations.get_conversation_with_messages!(session.conversation_id)

        messages =
          Enum.map(conversation.messages, fn m ->
            %{
              role: m.role,
              content: m.content,
              id: m.id,
              inserted_at: m.inserted_at
            }
          end)

        socket
        |> assign(:session, session)
        |> assign(:messages, messages)
    end
  end

  defp find_existing_session(org, workflow) do
    NLBuilder.list_sessions(org, status: "completed")
    |> Enum.find(fn s -> s.workflow_id == workflow.id end)
  end

  @impl true
  def handle_event("submit", %{"message" => message}, socket) when byte_size(message) > 0 do
    user_message = %{
      role: "user",
      content: String.trim(message),
      id: Ecto.UUID.generate(),
      inserted_at: DateTime.utc_now()
    }

    # Save to conversation
    Conversations.create_message(socket.assigns.session.conversation, %{
      role: "user",
      content: user_message.content
    })

    # Notify parent to handle AI response (async in parent context)
    send(self(), {:chat_message, socket.assigns.id, user_message.content, socket.assigns.session})

    {:noreply,
     socket
     |> assign(:messages, socket.assigns.messages ++ [user_message])
     |> assign(:input, "")
     |> assign(:streaming, true)}
  end

  def handle_event("submit", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("update_input", %{"message" => message}, socket) do
    {:noreply, assign(socket, :input, message)}
  end

  @impl true
  def handle_event("close", _, socket) do
    send(self(), :close_chat_panel)
    {:noreply, socket}
  end

  # Called from parent when AI response is ready
  def add_response(socket, response) do
    assistant_message = %{
      role: "assistant",
      content: response,
      id: Ecto.UUID.generate(),
      inserted_at: DateTime.utc_now()
    }

    # Save to conversation
    if socket.assigns.session do
      Conversations.create_message(socket.assigns.session.conversation, %{
        role: "assistant",
        content: response
      })
    end

    socket
    |> assign(:messages, socket.assigns.messages ++ [assistant_message])
    |> assign(:streaming, false)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="fixed inset-y-0 right-0 w-96 bg-base-100 shadow-xl flex flex-col z-50 border-l border-base-300">
      <!-- Header -->
      <div class="flex items-center justify-between p-4 border-b border-base-300">
        <h3 class="font-semibold text-lg flex items-center gap-2">
          <.icon name="hero-chat-bubble-left-right" class="w-5 h-5" />
          AI Assistant
        </h3>
        <button phx-click="close" phx-target={@myself} class="btn btn-ghost btn-sm btn-circle">
          <.icon name="hero-x-mark" class="w-5 h-5" />
        </button>
      </div>

      <!-- Messages -->
      <div
        class="flex-1 overflow-y-auto p-4 space-y-3"
        id={"chat-panel-messages-#{@id}"}
        phx-hook="ScrollToBottom"
      >
        <%= for message <- @messages do %>
          <div class={"chat #{if message.role == "user", do: "chat-end", else: "chat-start"}"}>
            <div class={"chat-bubble chat-bubble-sm #{if message.role == "user", do: "chat-bubble-primary", else: "chat-bubble-secondary"}"}>
              <div class="whitespace-pre-wrap text-sm"><%= message.content %></div>
            </div>
          </div>
        <% end %>

        <%= if @streaming do %>
          <div class="chat chat-start">
            <div class="chat-bubble chat-bubble-sm chat-bubble-secondary">
              <span class="loading loading-dots loading-sm"></span>
            </div>
          </div>
        <% end %>
      </div>

      <!-- Input -->
      <div class="p-3 border-t border-base-300">
        <form phx-submit="submit" phx-change="update_input" phx-target={@myself} class="flex gap-2">
          <input
            type="text"
            name="message"
            value={@input}
            placeholder="Describe what to change..."
            class="input input-bordered input-sm flex-1"
            autocomplete="off"
            disabled={@streaming}
          />
          <button type="submit" class="btn btn-primary btn-sm" disabled={@streaming || @input == ""}>
            <.icon name="hero-paper-airplane" class="w-4 h-4" />
          </button>
        </form>
      </div>
    </div>
    """
  end
end
