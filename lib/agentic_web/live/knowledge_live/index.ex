defmodule AgenticWeb.KnowledgeLive.Index do
  @moduledoc """
  LiveView for listing and managing knowledge sources.

  Displays knowledge sources with real-time status updates during processing.
  Integrates the UploadComponent for drag-drop file uploads.
  """

  use AgenticWeb, :live_view

  alias Agentic.Knowledge
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    org = Helpers.get_current_organization(socket)

    knowledge_sources =
      if org do
        sources = Knowledge.list_knowledge_sources(org)
        # Subscribe to status updates for each source
        Enum.each(sources, &subscribe_to_source/1)
        sources
      else
        []
      end

    {:ok,
     socket
     |> assign(:page_title, "Knowledge Bases")
     |> assign(:organization, org)
     |> assign(:knowledge_sources, knowledge_sources)}
  end

  @impl true
  def handle_params(_params, _url, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    source = Knowledge.get_knowledge_source!(id, socket.assigns.organization)

    case Knowledge.delete_knowledge_source(source) do
      {:ok, _} ->
        # Unsubscribe from the deleted source
        Phoenix.PubSub.unsubscribe(Agentic.PubSub, "knowledge:#{id}")

        {:noreply,
         socket
         |> put_flash(:info, "Knowledge source deleted successfully")
         |> assign(
           :knowledge_sources,
           Knowledge.list_knowledge_sources(socket.assigns.organization)
         )}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Failed to delete knowledge source")}
    end
  rescue
    Ecto.NoResultsError ->
      {:noreply, put_flash(socket, :error, "Knowledge source not found")}
  end

  @impl true
  def handle_info({:source_created, source}, socket) do
    # Subscribe to status updates for the new source
    subscribe_to_source(source)

    # Add to the list
    knowledge_sources = [source | socket.assigns.knowledge_sources]

    {:noreply,
     socket
     |> assign(:knowledge_sources, knowledge_sources)
     |> put_flash(:info, "Uploading #{source.file_name}...")}
  end

  @impl true
  def handle_info({:status_changed, updated_source}, socket) do
    # Update the source in the list
    knowledge_sources =
      Enum.map(socket.assigns.knowledge_sources, fn source ->
        if source.id == updated_source.id, do: updated_source, else: source
      end)

    socket =
      socket
      |> assign(:knowledge_sources, knowledge_sources)

    # Show flash when processing completes
    socket =
      if updated_source.status == "ready" do
        put_flash(socket, :info, "#{updated_source.file_name} is ready!")
      else
        socket
      end

    {:noreply, socket}
  end

  @impl true
  def handle_info({:processing_failed, source, reason}, socket) do
    # Update the source in the list
    knowledge_sources =
      Enum.map(socket.assigns.knowledge_sources, fn s ->
        if s.id == source.id, do: source, else: s
      end)

    {:noreply,
     socket
     |> assign(:knowledge_sources, knowledge_sources)
     |> put_flash(:error, "Processing failed for #{source.file_name}: #{reason}")}
  end

  defp subscribe_to_source(source) do
    Phoenix.PubSub.subscribe(Agentic.PubSub, "knowledge:#{source.id}")
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <div class="flex flex-col lg:flex-row justify-between items-start lg:items-center gap-4 mb-8">
        <div>
          <h1 class="text-3xl font-bold">Knowledge Bases</h1>
          <p class="text-base-content/60 mt-1">
            Upload documents to create searchable knowledge for your assistants and workflows
          </p>
        </div>
      </div>

      <%= if @organization == nil do %>
        <div class="alert alert-warning">
          <span>Please create an organization first to manage knowledge bases.</span>
        </div>
      <% else %>
        <!-- Upload section -->
        <div class="card bg-base-100 shadow-xl mb-8">
          <div class="card-body">
            <h2 class="card-title text-lg mb-4">Upload Documents</h2>
            <.live_component
              module={AgenticWeb.KnowledgeLive.UploadComponent}
              id="knowledge-upload"
              organization={@organization}
            />
          </div>
        </div>
        
    <!-- Knowledge sources list -->
        <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
          <%= for source <- @knowledge_sources do %>
            <div class="card bg-base-100 shadow-xl">
              <div class="card-body">
                <div class="flex items-start justify-between gap-2">
                  <div class="flex items-center gap-3 min-w-0">
                    {file_type_icon(source.file_type)}
                    <div class="min-w-0">
                      <h2
                        class="card-title text-base truncate"
                        title={source.name || source.file_name}
                      >
                        {source.name || source.file_name}
                      </h2>
                      <p class="text-xs text-base-content/60">{source.file_name}</p>
                    </div>
                  </div>
                  {status_badge(source.status)}
                </div>

                <%= if source.status in ["uploading", "extracting_text", "chunking", "embedding"] do %>
                  <div class="mt-4">
                    <div class="flex items-center gap-2">
                      <span class="loading loading-spinner loading-sm"></span>
                      <span class="text-sm text-base-content/60">
                        {processing_stage_label(source.status)}
                      </span>
                    </div>
                    <progress
                      class="progress progress-info w-full mt-2"
                      value={processing_progress(source.status)}
                      max="100"
                    >
                    </progress>
                  </div>
                <% end %>

                <%= if source.status == "ready" do %>
                  <div class="mt-4 flex items-center gap-2 text-sm text-base-content/60">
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
                        d="M19 11H5m14 0a2 2 0 012 2v6a2 2 0 01-2 2H5a2 2 0 01-2-2v-6a2 2 0 012-2m14 0V9a2 2 0 00-2-2M5 11V9a2 2 0 012-2m0 0V5a2 2 0 012-2h6a2 2 0 012 2v2M7 7h10"
                      />
                    </svg>
                    <span>{source.chunk_count || 0} chunks</span>
                  </div>
                <% end %>

                <%= if source.status == "failed" do %>
                  <div class="mt-4 text-sm text-error">
                    <p>{source.error_message || "Processing failed"}</p>
                  </div>
                <% end %>

                <div class="text-xs text-base-content/40 mt-4">
                  Updated {format_datetime(source.updated_at)}
                </div>

                <div class="card-actions justify-end mt-4">
                  <button
                    phx-click="delete"
                    phx-value-id={source.id}
                    data-confirm="Are you sure you want to delete this knowledge source? All indexed content will be removed."
                    class="btn btn-sm btn-ghost text-error"
                  >
                    Delete
                  </button>
                </div>
              </div>
            </div>
          <% end %>

          <%= if @knowledge_sources == [] do %>
            <div class="col-span-full text-center py-12 text-base-content/60">
              <svg
                xmlns="http://www.w3.org/2000/svg"
                class="h-16 w-16 mx-auto mb-4 opacity-50"
                fill="none"
                viewBox="0 0 24 24"
                stroke="currentColor"
              >
                <path
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  stroke-width="2"
                  d="M19.5 14.25v-2.625a3.375 3.375 0 00-3.375-3.375h-1.5A1.125 1.125 0 0113.5 7.125v-1.5a3.375 3.375 0 00-3.375-3.375H8.25m0 12.75h7.5m-7.5 3H12M10.5 2.25H5.625c-.621 0-1.125.504-1.125 1.125v17.25c0 .621.504 1.125 1.125 1.125h12.75c.621 0 1.125-.504 1.125-1.125V11.25a9 9 0 00-9-9z"
                />
              </svg>
              <p class="text-lg font-medium">No knowledge bases yet</p>
              <p class="text-sm mt-1">Upload your first document using the form above</p>
            </div>
          <% end %>
        </div>
      <% end %>
    </div>
    """
  end

  defp file_type_icon("pdf") do
    assigns = %{}

    ~H"""
    <div class="p-2 bg-error/10 rounded-lg">
      <svg
        xmlns="http://www.w3.org/2000/svg"
        class="h-6 w-6 text-error"
        fill="none"
        viewBox="0 0 24 24"
        stroke="currentColor"
      >
        <path
          stroke-linecap="round"
          stroke-linejoin="round"
          stroke-width="2"
          d="M7 21h10a2 2 0 002-2V9.414a1 1 0 00-.293-.707l-5.414-5.414A1 1 0 0012.586 3H7a2 2 0 00-2 2v14a2 2 0 002 2z"
        />
      </svg>
    </div>
    """
  end

  defp file_type_icon("markdown") do
    assigns = %{}

    ~H"""
    <div class="p-2 bg-primary/10 rounded-lg">
      <svg
        xmlns="http://www.w3.org/2000/svg"
        class="h-6 w-6 text-primary"
        fill="none"
        viewBox="0 0 24 24"
        stroke="currentColor"
      >
        <path
          stroke-linecap="round"
          stroke-linejoin="round"
          stroke-width="2"
          d="M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z"
        />
      </svg>
    </div>
    """
  end

  defp file_type_icon(_text) do
    assigns = %{}

    ~H"""
    <div class="p-2 bg-info/10 rounded-lg">
      <svg
        xmlns="http://www.w3.org/2000/svg"
        class="h-6 w-6 text-info"
        fill="none"
        viewBox="0 0 24 24"
        stroke="currentColor"
      >
        <path
          stroke-linecap="round"
          stroke-linejoin="round"
          stroke-width="2"
          d="M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z"
        />
      </svg>
    </div>
    """
  end

  defp status_badge("ready") do
    assigns = %{}

    ~H"""
    <span class="badge badge-success gap-1">
      <svg
        xmlns="http://www.w3.org/2000/svg"
        class="h-3 w-3"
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
    <span class="badge badge-error gap-1">
      <svg
        xmlns="http://www.w3.org/2000/svg"
        class="h-3 w-3"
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
    <span class="badge badge-info gap-1">
      <span class="loading loading-spinner loading-xs"></span> Processing
    </span>
    """
  end

  defp processing_stage_label("uploading"), do: "Uploading..."
  defp processing_stage_label("extracting_text"), do: "Extracting text..."
  defp processing_stage_label("chunking"), do: "Chunking content..."
  defp processing_stage_label("embedding"), do: "Generating embeddings..."
  defp processing_stage_label(_), do: "Processing..."

  defp processing_progress("uploading"), do: 10
  defp processing_progress("extracting_text"), do: 30
  defp processing_progress("chunking"), do: 60
  defp processing_progress("embedding"), do: 85
  defp processing_progress(_), do: 50

  defp format_datetime(nil), do: "Never"

  defp format_datetime(datetime) do
    Calendar.strftime(datetime, "%b %d, %Y %H:%M")
  end
end
