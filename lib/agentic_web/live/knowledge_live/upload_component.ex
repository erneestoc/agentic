defmodule AgenticWeb.KnowledgeLive.UploadComponent do
  @moduledoc """
  LiveComponent for file upload with drag-drop support.

  Supports uploading PDF, text, and markdown files up to 20MB.
  Shows per-file progress bars and handles upload completion by
  creating a KnowledgeSource and enqueueing the DocumentProcessor job.
  """

  use AgenticWeb, :live_component

  alias Agentic.Knowledge
  alias Agentic.Workers.DocumentProcessor

  require Logger

  @impl true
  def mount(socket) do
    {:ok,
     socket
     |> allow_upload(:documents,
       accept: ~w(.pdf .txt .md .markdown),
       max_entries: 10,
       max_file_size: 20_000_000,
       auto_upload: true,
       progress: &handle_progress/3
     )}
  end

  @impl true
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="w-full">
      <form id="upload-form" phx-submit="save" phx-change="validate" phx-target={@myself}>
        <div
          class="border-2 border-dashed border-base-300 rounded-lg p-8 text-center hover:border-primary transition-colors cursor-pointer"
          phx-drop-target={@uploads.documents.ref}
        >
          <div class="flex flex-col items-center gap-3">
            <svg
              xmlns="http://www.w3.org/2000/svg"
              class="h-12 w-12 text-base-content/40"
              fill="none"
              viewBox="0 0 24 24"
              stroke="currentColor"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                stroke-width="2"
                d="M7 16a4 4 0 01-.88-7.903A5 5 0 1115.9 6L16 6a5 5 0 011 9.9M15 13l-3-3m0 0l-3 3m3-3v12"
              />
            </svg>
            <div>
              <label for={@uploads.documents.ref} class="text-primary cursor-pointer hover:underline">
                Browse files
              </label>
              <span class="text-base-content/60"> or drag and drop</span>
            </div>
            <p class="text-sm text-base-content/40">PDF, TXT, Markdown up to 20MB</p>
            <.live_file_input upload={@uploads.documents} class="hidden" />
          </div>
        </div>
      </form>
      
    <!-- Upload entries with progress -->
      <div :if={@uploads.documents.entries != []} class="mt-4 space-y-3">
        <div
          :for={entry <- @uploads.documents.entries}
          class="flex items-center gap-3 p-3 bg-base-200 rounded-lg"
        >
          <div class="flex-shrink-0">
            {file_icon(entry.client_name)}
          </div>
          <div class="flex-1 min-w-0">
            <p class="text-sm font-medium truncate">{entry.client_name}</p>
            <div class="w-full bg-base-300 rounded-full h-2 mt-1">
              <div
                class="bg-primary h-2 rounded-full transition-all duration-300"
                style={"width: #{entry.progress}%"}
              >
              </div>
            </div>
            <p :if={entry.progress < 100} class="text-xs text-base-content/60 mt-1">
              Uploading... {entry.progress}%
            </p>
            <p :if={entry.progress == 100} class="text-xs text-success mt-1">
              Processing...
            </p>
          </div>
          <button
            type="button"
            phx-click="cancel-upload"
            phx-value-ref={entry.ref}
            phx-target={@myself}
            class="btn btn-ghost btn-xs btn-circle"
            aria-label="Cancel upload"
          >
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
          </button>
        </div>
      </div>
      
    <!-- Upload errors -->
      <div :for={err <- upload_errors(@uploads.documents)} class="mt-3 alert alert-error">
        <svg
          xmlns="http://www.w3.org/2000/svg"
          class="stroke-current shrink-0 h-5 w-5"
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
        <span>{error_to_string(err)}</span>
      </div>
      
    <!-- Entry-specific errors -->
      <div :for={entry <- @uploads.documents.entries} :if={entry.errors != []} class="mt-3">
        <div :for={err <- entry.errors} class="alert alert-error">
          <svg
            xmlns="http://www.w3.org/2000/svg"
            class="stroke-current shrink-0 h-5 w-5"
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
          <span>{entry.client_name}: {error_to_string(err)}</span>
        </div>
      </div>
    </div>
    """
  end

  @impl true
  def handle_event("validate", _params, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("save", _params, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("cancel-upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :documents, ref)}
  end

  # Called by allow_upload when upload progress changes
  defp handle_progress(:documents, entry, socket) do
    if entry.done? do
      consume_uploaded_entry(socket, entry, fn %{path: temp_path} ->
        process_uploaded_file(socket, entry, temp_path)
      end)
    end

    {:noreply, socket}
  end

  defp process_uploaded_file(socket, entry, temp_path) do
    organization = socket.assigns.organization

    # Determine file type from extension
    file_type = file_type_from_name(entry.client_name)

    # Copy temp file to a processing location (temp files are cleaned up after consume)
    processing_dir = Application.get_env(:agentic, :upload_dir, "/tmp/agentic_uploads")
    File.mkdir_p!(processing_dir)

    dest_path = Path.join(processing_dir, "#{Ecto.UUID.generate()}_#{entry.client_name}")
    File.cp!(temp_path, dest_path)

    # Create knowledge source
    source_attrs = %{
      name: entry.client_name,
      file_name: entry.client_name,
      file_type: file_type,
      file_path: dest_path,
      status: "uploading"
    }

    case Knowledge.create_knowledge_source(organization, source_attrs) do
      {:ok, source} ->
        # Enqueue processing job
        # Get the default OpenAI credential for the organization (if configured)
        credential_id = get_embedding_credential(organization)

        %{
          knowledge_source_id: source.id,
          file_path: dest_path,
          credential_id: credential_id
        }
        |> DocumentProcessor.new()
        |> Oban.insert()

        # Notify parent LiveView
        send(self(), {:source_created, source})

        {:ok, source}

      {:error, changeset} ->
        Logger.error("Failed to create knowledge source: #{inspect(changeset)}")
        File.rm(dest_path)
        {:error, "Failed to create knowledge source"}
    end
  end

  defp file_type_from_name(name) do
    name
    |> Path.extname()
    |> String.downcase()
    |> case do
      ".pdf" -> "pdf"
      ".txt" -> "text"
      ".md" -> "markdown"
      ".markdown" -> "markdown"
      _ -> "text"
    end
  end

  defp get_embedding_credential(organization) do
    # Try to find an OpenAI credential for the organization
    # For now, use a configured default or nil (worker will handle)
    case Agentic.Credentials.list_credentials_by_provider(organization, "openai") do
      [credential | _] -> credential.id
      [] -> nil
    end
  end

  defp file_icon(name) do
    ext = name |> Path.extname() |> String.downcase()

    icon_class = "h-8 w-8"

    case ext do
      ".pdf" ->
        assigns = %{class: icon_class}

        ~H"""
        <svg
          xmlns="http://www.w3.org/2000/svg"
          class={@class}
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
        """

      _ ->
        assigns = %{class: icon_class}

        ~H"""
        <svg
          xmlns="http://www.w3.org/2000/svg"
          class={@class}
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
        """
    end
  end

  defp error_to_string(:too_large), do: "File is too large (max 20MB)"
  defp error_to_string(:too_many_files), do: "Too many files (max 10)"
  defp error_to_string(:not_accepted), do: "File type not accepted (PDF, TXT, Markdown only)"
  defp error_to_string(err), do: inspect(err)
end
