defmodule AgenticWeb.WorkflowLive.VariablePickerComponent do
  @moduledoc """
  Live component for browsing and inserting workflow variables.

  Shows upstream node outputs in a searchable dropdown.
  Selecting a variable inserts {{node.output}} syntax into the target field.
  """
  use AgenticWeb, :live_component

  @impl true
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(:variables, assigns.variables)
     |> assign(:field_id, assigns.field_id)
     |> assign(:search, "")
     |> assign(:show_dropdown, false)}
  end

  @impl true
  def handle_event("toggle_dropdown", _, socket) do
    {:noreply, assign(socket, :show_dropdown, !socket.assigns.show_dropdown)}
  end

  @impl true
  def handle_event("search", %{"search" => search}, socket) do
    {:noreply, assign(socket, :search, search)}
  end

  @impl true
  def handle_event("select_variable", %{"path" => path}, socket) do
    # Send selection to parent
    send(self(), {:variable_selected, socket.assigns.field_id, "{{#{path}}}"})

    {:noreply,
     socket
     |> assign(:show_dropdown, false)
     |> assign(:search, "")}
  end

  @impl true
  def handle_event("close_dropdown", _, socket) do
    {:noreply, assign(socket, :show_dropdown, false)}
  end

  defp filtered_variables(variables, "") do
    variables
  end

  defp filtered_variables(variables, search) do
    search = String.downcase(search)

    Enum.filter(variables, fn var ->
      String.contains?(String.downcase(var.path), search) ||
        String.contains?(String.downcase(var.node_name), search)
    end)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="relative inline-block">
      <button
        type="button"
        class="btn btn-ghost btn-xs"
        phx-click="toggle_dropdown"
        phx-target={@myself}
        title="Insert variable"
      >
        <.icon name="hero-variable" class="w-4 h-4" />
      </button>

      <%= if @show_dropdown do %>
        <div
          class="absolute z-50 mt-1 w-72 bg-base-100 border border-base-300 rounded-lg shadow-lg right-0"
          phx-click-away="close_dropdown"
          phx-target={@myself}
        >
          <!-- Search -->
          <div class="p-2 border-b border-base-300">
            <input
              type="text"
              placeholder="Search variables..."
              value={@search}
              phx-keyup="search"
              phx-target={@myself}
              name="search"
              class="input input-bordered input-sm w-full"
              autofocus
            />
          </div>

          <!-- Variable List -->
          <div class="max-h-60 overflow-y-auto">
            <%= if @variables == [] do %>
              <div class="p-4 text-center text-base-content/60 text-sm">
                No upstream variables available.
                <p class="text-xs mt-1">Connect nodes to make their outputs available.</p>
              </div>
            <% else %>
              <%= for var <- filtered_variables(@variables, @search) do %>
                <button
                  type="button"
                  class="w-full px-3 py-2 text-left hover:bg-base-200 flex items-center gap-2"
                  phx-click="select_variable"
                  phx-value-path={var.path}
                  phx-target={@myself}
                >
                  <div class="flex-1">
                    <div class="font-mono text-sm text-primary">{"{{#{var.path}}}"}</div>
                    <div class="text-xs text-base-content/60">
                      <%= var.node_name %> &rarr; <%= var.output_name %>
                    </div>
                  </div>
                </button>
              <% end %>
            <% end %>
          </div>
        </div>
      <% end %>
    </div>
    """
  end
end
