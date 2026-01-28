defmodule AgenticWeb.WorkflowLive.VersionHistoryComponent do
  @moduledoc """
  LiveComponent for displaying workflow version history.

  Provides a timeline view of workflow versions, diff display between
  current state and selected version, and restore functionality.
  """

  use AgenticWeb, :live_component

  alias Agentic.Workflows

  @impl true
  def update(assigns, socket) do
    versions = Workflows.list_versions(assigns.workflow)

    {:ok,
     socket
     |> assign(:workflow, assigns.workflow)
     |> assign(:versions, versions)
     |> assign(:selected_version, nil)
     |> assign(:diff_data, nil)
     |> assign(:show_restore_modal, false)}
  end

  @impl true
  def handle_event("select_version", %{"id" => id}, socket) do
    version = Enum.find(socket.assigns.versions, &(&1.id == id))
    diff_data = Workflows.diff_from_current(socket.assigns.workflow, id)

    {:noreply,
     socket
     |> assign(:selected_version, version)
     |> assign(:diff_data, diff_data)}
  end

  @impl true
  def handle_event("show_restore_modal", _, socket) do
    {:noreply, assign(socket, :show_restore_modal, true)}
  end

  @impl true
  def handle_event("hide_restore_modal", _, socket) do
    {:noreply, assign(socket, :show_restore_modal, false)}
  end

  @impl true
  def handle_event("restore_version", _, socket) do
    version = socket.assigns.selected_version

    case Workflows.restore_version(socket.assigns.workflow, version.id) do
      {:ok, workflow} ->
        # Notify parent to reload workflow
        send(self(), {:workflow_restored, workflow})

        {:noreply,
         socket
         |> assign(:show_restore_modal, false)
         |> put_flash(:info, "Restored to version #{version.version_number}")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to restore version")}
    end
  end

  @impl true
  def handle_event("create_version", _, socket) do
    case Workflows.create_version_snapshot(socket.assigns.workflow, summary: "Manual save") do
      {:ok, version} ->
        versions = [version | socket.assigns.versions]
        {:noreply, assign(socket, :versions, versions)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to save version")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="h-full flex flex-col bg-base-200">
      <div class="p-4 border-b border-base-300 flex justify-between items-center">
        <h3 class="font-semibold">Version History</h3>
        <button phx-click="create_version" phx-target={@myself} class="btn btn-sm btn-ghost">
          <.icon name="hero-plus" class="w-4 h-4" /> Save Version
        </button>
      </div>

      <div class="flex-1 overflow-y-auto">
        <%= if @versions == [] do %>
          <div class="p-4 text-center text-base-content/60">
            <p>No versions saved yet.</p>
            <p class="text-sm">Click "Save Version" to create a snapshot.</p>
          </div>
        <% else %>
          <!-- Timeline -->
          <ul class="timeline timeline-vertical timeline-compact px-4 py-2">
            <%= for {version, idx} <- Enum.with_index(@versions) do %>
              <li>
                <hr :if={idx > 0} />
                <div class="timeline-start text-xs text-base-content/60 w-20">
                  {format_time(version.inserted_at)}
                </div>
                <div class="timeline-middle">
                  <div class={"w-3 h-3 rounded-full #{if @selected_version && @selected_version.id == version.id, do: "bg-primary", else: "bg-base-content/30"}"}>
                  </div>
                </div>
                <div
                  class={"timeline-end timeline-box cursor-pointer hover:bg-base-300 transition-colors #{if @selected_version && @selected_version.id == version.id, do: "border-primary", else: ""}"}
                  phx-click="select_version"
                  phx-value-id={version.id}
                  phx-target={@myself}
                >
                  <div class="font-medium text-sm">v{version.version_number}</div>
                  <div class="text-xs text-base-content/70">{version.change_summary}</div>
                </div>
                <hr :if={idx < length(@versions) - 1} />
              </li>
            <% end %>
          </ul>
        <% end %>
      </div>
      
    <!-- Diff View -->
      <%= if @diff_data do %>
        <div class="border-t border-base-300 p-4 max-h-80 overflow-y-auto">
          <div class="flex justify-between items-center mb-3">
            <h4 class="font-medium text-sm">Changes from v{@selected_version.version_number}</h4>
            <button
              phx-click="show_restore_modal"
              phx-target={@myself}
              class="btn btn-sm btn-outline btn-primary"
            >
              <.icon name="hero-arrow-path" class="w-4 h-4" /> Restore
            </button>
          </div>

          <%= if @diff_data.diff == %{} do %>
            <p class="text-sm text-base-content/60">No changes from this version.</p>
          <% else %>
            <div class="space-y-2">
              <%= for {key, changes} <- @diff_data.diff do %>
                <.diff_item key={key} changes={changes} />
              <% end %>
            </div>
          <% end %>
        </div>
      <% end %>
      
    <!-- Restore Confirmation Modal -->
      <%= if @show_restore_modal do %>
        <div class="modal modal-open">
          <div class="modal-box">
            <h3 class="font-bold text-lg">Restore Version?</h3>
            <p class="py-4">
              This will restore the workflow to version {@selected_version.version_number}.
              A new version will be created with the restored content.
            </p>
            <div class="modal-action">
              <button class="btn btn-ghost" phx-click="hide_restore_modal" phx-target={@myself}>
                Cancel
              </button>
              <button class="btn btn-primary" phx-click="restore_version" phx-target={@myself}>
                Restore
              </button>
            </div>
          </div>
          <div class="modal-backdrop" phx-click="hide_restore_modal" phx-target={@myself}></div>
        </div>
      <% end %>
    </div>
    """
  end

  defp diff_item(assigns) do
    ~H"""
    <div class="text-xs bg-base-300 rounded p-2">
      <span class="font-medium">{@key}:</span>
      <span class="text-base-content/70 ml-1">{summarize_change(@changes)}</span>
    </div>
    """
  end

  defp summarize_change(changes) when is_list(changes) do
    case length(changes) do
      1 -> "added"
      2 -> "changed"
      3 -> "removed"
      _ -> "modified"
    end
  end

  defp summarize_change(changes) when is_map(changes) do
    count = map_size(changes)
    "#{count} field(s) changed"
  end

  defp summarize_change(_), do: "modified"

  defp format_time(datetime) do
    Calendar.strftime(datetime, "%b %d %H:%M")
  end
end
