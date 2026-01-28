defmodule AgenticWeb.KnowledgeLive.Show do
  @moduledoc """
  LiveView for viewing a single knowledge source.

  Shows detailed information about the knowledge source including
  its chunks and processing status.
  """

  use AgenticWeb, :live_view

  alias Agentic.Knowledge
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    org = Helpers.get_current_organization(socket)
    source = Knowledge.get_knowledge_source_with_chunks!(id, org)

    # Subscribe to status updates
    Phoenix.PubSub.subscribe(Agentic.PubSub, "knowledge:#{source.id}")

    {:ok,
     socket
     |> assign(:page_title, source.name || source.file_name)
     |> assign(:organization, org)
     |> assign(:source, source)}
  end

  @impl true
  def handle_info({:status_changed, updated_source}, socket) do
    # Reload to get updated chunks (org-scoped)
    source =
      Knowledge.get_knowledge_source_with_chunks!(updated_source.id, socket.assigns.organization)

    {:noreply, assign(socket, :source, source)}
  end

  @impl true
  def handle_info({:processing_failed, source, _reason}, socket) do
    source = Knowledge.get_knowledge_source_with_chunks!(source.id, socket.assigns.organization)
    {:noreply, assign(socket, :source, source)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <div class="mb-6">
        <.link navigate={~p"/knowledge"} class="btn btn-ghost btn-sm gap-2">
          <svg
            xmlns="http://www.w3.org/2000/svg"
            class="h-4 w-4"
            fill="none"
            viewBox="0 0 24 24"
            stroke="currentColor"
          >
            <path
              stroke-linecap="round"
              stroke-linejoin="round"
              stroke-width="2"
              d="M10 19l-7-7m0 0l7-7m-7 7h18"
            />
          </svg>
          Back to Knowledge Bases
        </.link>
      </div>

      <div class="card bg-base-100 shadow-xl">
        <div class="card-body">
          <div class="flex items-start justify-between">
            <div>
              <h1 class="text-2xl font-bold">{@source.name || @source.file_name}</h1>
              <p class="text-base-content/60 mt-1">{@source.file_name}</p>
            </div>
            {status_badge(@source.status)}
          </div>

          <div class="divider"></div>

          <div class="grid grid-cols-2 md:grid-cols-4 gap-4">
            <div class="stat bg-base-200 rounded-lg">
              <div class="stat-title">File Type</div>
              <div class="stat-value text-lg">{String.upcase(@source.file_type)}</div>
            </div>
            <div class="stat bg-base-200 rounded-lg">
              <div class="stat-title">Chunks</div>
              <div class="stat-value text-lg">{@source.chunk_count || 0}</div>
            </div>
            <div class="stat bg-base-200 rounded-lg">
              <div class="stat-title">Status</div>
              <div class="stat-value text-lg capitalize">{@source.status}</div>
            </div>
            <div class="stat bg-base-200 rounded-lg">
              <div class="stat-title">Created</div>
              <div class="stat-value text-lg">{format_date(@source.inserted_at)}</div>
            </div>
          </div>

          <%= if @source.status == "failed" && @source.error_message do %>
            <div class="alert alert-error mt-4">
              <svg
                xmlns="http://www.w3.org/2000/svg"
                class="stroke-current shrink-0 h-6 w-6"
                fill="none"
                viewBox="0 0 24 24"
              >
                <path
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  stroke-width="2"
                  d="M10 14l2-2m0 0l2-2m-2 2l-2-2m2 2l2 2m7-2a9 9 0 11-18 0 9 9 0 0118 0z"
                />
              </svg>
              <span>{@source.error_message}</span>
            </div>
          <% end %>

          <%= if @source.status == "ready" && length(@source.chunks) > 0 do %>
            <div class="mt-6">
              <h2 class="text-lg font-semibold mb-4">Content Chunks</h2>
              <div class="space-y-3 max-h-96 overflow-y-auto">
                <%= for chunk <- @source.chunks do %>
                  <div class="p-4 bg-base-200 rounded-lg">
                    <div class="flex justify-between items-center mb-2">
                      <span class="text-sm font-medium">Chunk #{chunk.chunk_index + 1}</span>
                      <span class="text-xs text-base-content/60">
                        {String.length(chunk.content)} chars
                      </span>
                    </div>
                    <p class="text-sm text-base-content/80 whitespace-pre-wrap line-clamp-4">
                      {chunk.content}
                    </p>
                  </div>
                <% end %>
              </div>
            </div>
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  defp status_badge("ready") do
    assigns = %{}

    ~H"""
    <span class="badge badge-success badge-lg gap-1">
      <svg
        xmlns="http://www.w3.org/2000/svg"
        class="h-4 w-4"
        fill="none"
        viewBox="0 0 24 24"
        stroke="currentColor"
      >
        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M5 13l4 4L19 7" />
      </svg>
      Ready
    </span>
    """
  end

  defp status_badge("failed") do
    assigns = %{}

    ~H"""
    <span class="badge badge-error badge-lg gap-1">
      <svg
        xmlns="http://www.w3.org/2000/svg"
        class="h-4 w-4"
        fill="none"
        viewBox="0 0 24 24"
        stroke="currentColor"
      >
        <path
          stroke-linecap="round"
          stroke-linejoin="round"
          stroke-width="2"
          d="M6 18L18 6M6 6l12 12"
        />
      </svg>
      Failed
    </span>
    """
  end

  defp status_badge(_processing) do
    assigns = %{}

    ~H"""
    <span class="badge badge-info badge-lg gap-1">
      <span class="loading loading-spinner loading-sm"></span> Processing
    </span>
    """
  end

  defp format_date(nil), do: "Unknown"

  defp format_date(datetime) do
    Calendar.strftime(datetime, "%b %d, %Y")
  end
end
