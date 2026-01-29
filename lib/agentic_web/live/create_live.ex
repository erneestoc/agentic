defmodule AgenticWeb.CreateLive do
  @moduledoc """
  LiveView for natural language workflow building.

  Users can describe what they want to build in plain English,
  and the AI will create the workflow for them.
  """
  use AgenticWeb, :live_view

  alias Agentic.NLBuilder
  alias Agentic.NLBuilder.Agent, as: NLBuilderAgent
  alias Agentic.Conversations
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    org = Helpers.get_current_organization(socket)
    user = socket.assigns.current_scope.user

    # Create a new NL builder session
    {:ok, session} = NLBuilder.create_session(org, user)

    # Welcome message from AI
    welcome_message = %{
      role: "assistant",
      content: """
      Hi! I'm here to help you build a workflow. Describe what you'd like to automate and I'll create it for you.

      For example, you could say:
      - "When I receive a webhook, summarize the data and send it to Slack"
      - "Every morning at 9am, check my calendar and send me a summary"
      - "When an email arrives, extract key information and save to a database"

      What would you like to build?
      """,
      id: Ecto.UUID.generate(),
      inserted_at: DateTime.utc_now()
    }

    {:ok,
     socket
     |> assign(:page_title, "Create Workflow")
     |> assign(:organization, org)
     |> assign(:session, session)
     |> assign(:messages, [welcome_message])
     |> assign(:input, "")
     |> assign(:streaming, false)
     |> assign(:streaming_content, "")
     |> assign(:workflow_id, nil)}
  end

  @impl true
  def handle_event("submit", %{"message" => message}, socket) when byte_size(message) > 0 do
    # Add user message to display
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

    # Extract assigns before start_async to avoid copying whole socket
    assigns = socket.assigns

    # Start async AI response
    socket =
      socket
      |> assign(:messages, socket.assigns.messages ++ [user_message])
      |> assign(:input, "")
      |> assign(:streaming, true)
      |> assign(:streaming_content, "")
      |> start_async(:ai_response, fn ->
        generate_ai_response(assigns, user_message.content)
      end)

    {:noreply, socket}
  end

  def handle_event("submit", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("update_input", %{"message" => message}, socket) do
    {:noreply, assign(socket, :input, message)}
  end

  @impl true
  def handle_async(:ai_response, {:ok, result}, socket) do
    case result do
      {:ok, response, workflow_id} ->
        # Add assistant message
        assistant_message = %{
          role: "assistant",
          content: response,
          id: Ecto.UUID.generate(),
          inserted_at: DateTime.utc_now()
        }

        # Save to conversation
        Conversations.create_message(socket.assigns.session.conversation, %{
          role: "assistant",
          content: response
        })

        socket =
          socket
          |> assign(:messages, socket.assigns.messages ++ [assistant_message])
          |> assign(:streaming, false)
          |> assign(:streaming_content, "")
          |> assign(:workflow_id, workflow_id || socket.assigns.workflow_id)

        {:noreply, socket}

      {:error, reason} ->
        error_message = %{
          role: "assistant",
          content: "I encountered an error: #{inspect(reason)}. Please try again.",
          id: Ecto.UUID.generate(),
          inserted_at: DateTime.utc_now()
        }

        socket =
          socket
          |> assign(:messages, socket.assigns.messages ++ [error_message])
          |> assign(:streaming, false)
          |> assign(:streaming_content, "")

        {:noreply, socket}
    end
  end

  @impl true
  def handle_async(:ai_response, {:exit, reason}, socket) do
    error_message = %{
      role: "assistant",
      content: "Something went wrong. Please try again.",
      id: Ecto.UUID.generate(),
      inserted_at: DateTime.utc_now()
    }

    socket =
      socket
      |> assign(:messages, socket.assigns.messages ++ [error_message])
      |> assign(:streaming, false)
      |> put_flash(:error, "AI response failed: #{inspect(reason)}")

    {:noreply, socket}
  end

  @impl true
  def handle_info({:stream_token, token}, socket) do
    {:noreply, assign(socket, :streaming_content, socket.assigns.streaming_content <> token)}
  end

  # Generate AI response using the NL Builder Agent
  defp generate_ai_response(assigns, user_message) do
    # Build messages from conversation history for context
    conversation_messages =
      assigns.messages
      # Skip the initial welcome message (has no database-persisted id pattern)
      |> Enum.reject(fn m -> m.id == nil end)
      |> Enum.map(fn m -> %{role: m.role, content: m.content} end)

    # Add the new user message
    messages = conversation_messages ++ [%{role: "user", content: user_message}]

    # Run the agent
    NLBuilderAgent.run(assigns.organization, messages)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="h-screen flex flex-col bg-base-200">
      <!-- Header -->
      <header class="navbar bg-base-100 shadow-sm px-4">
        <div class="flex-1">
          <.link navigate={~p"/workflows"} class="btn btn-ghost btn-sm gap-2">
            <.icon name="hero-arrow-left" class="w-4 h-4" />
            Workflows
          </.link>
        </div>
        <div class="flex-none">
          <h1 class="text-lg font-semibold">Create Workflow</h1>
        </div>
        <div class="flex-1 flex justify-end">
          <%= if @workflow_id do %>
            <.link navigate={~p"/workflows/#{@workflow_id}/builder"} class="btn btn-primary btn-sm gap-2">
              <.icon name="hero-eye" class="w-4 h-4" />
              View Workflow
            </.link>
          <% end %>
        </div>
      </header>

      <!-- Chat Messages -->
      <div class="flex-1 overflow-y-auto p-4 space-y-4" id="chat-messages" phx-hook="ScrollToBottom">
        <%= for message <- @messages do %>
          <div class={"chat #{if message.role == "user", do: "chat-end", else: "chat-start"}"}>
            <div class="chat-image avatar placeholder">
              <div class={"w-10 rounded-full #{if message.role == "user", do: "bg-primary", else: "bg-secondary"}"}>
                <span class="text-white text-xs">
                  <%= if message.role == "user", do: "You", else: "AI" %>
                </span>
              </div>
            </div>
            <div class={"chat-bubble #{if message.role == "user", do: "chat-bubble-primary", else: "chat-bubble-secondary"}"}>
              <div class="whitespace-pre-wrap"><%= message.content %></div>
            </div>
          </div>
        <% end %>

        <!-- Streaming message -->
        <%= if @streaming do %>
          <div class="chat chat-start">
            <div class="chat-image avatar placeholder">
              <div class="w-10 rounded-full bg-secondary">
                <span class="text-white text-xs">AI</span>
              </div>
            </div>
            <div class="chat-bubble chat-bubble-secondary">
              <%= if @streaming_content == "" do %>
                <span class="loading loading-dots loading-sm"></span>
              <% else %>
                <div class="whitespace-pre-wrap"><%= @streaming_content %></div>
                <span class="loading loading-dots loading-xs ml-1"></span>
              <% end %>
            </div>
          </div>
        <% end %>
      </div>

      <!-- Input Area -->
      <div class="p-4 bg-base-100 border-t border-base-300">
        <form phx-submit="submit" phx-change="update_input" class="flex gap-2">
          <input
            type="text"
            name="message"
            value={@input}
            placeholder="Describe what you want to build..."
            class="input input-bordered flex-1"
            autocomplete="off"
            disabled={@streaming}
          />
          <button
            type="submit"
            class="btn btn-primary"
            disabled={@streaming || @input == ""}
          >
            <%= if @streaming do %>
              <span class="loading loading-spinner loading-sm"></span>
            <% else %>
              <.icon name="hero-paper-airplane" class="w-5 h-5" />
            <% end %>
          </button>
        </form>
        <p class="text-xs text-base-content/50 mt-2 text-center">
          Describe your workflow in plain English. I'll create the nodes and connections for you.
        </p>
      </div>
    </div>
    """
  end
end
