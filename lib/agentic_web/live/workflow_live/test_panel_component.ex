defmodule AgenticWeb.WorkflowLive.TestPanelComponent do
  @moduledoc """
  Live component for testing workflows with sample data.

  Provides:
  - JSON input textarea for test data
  - Dry run toggle (simulate external calls vs real execution)
  - Step-by-step execution trace showing each node's output
  - Save and load test cases for reuse
  """
  use AgenticWeb, :live_component

  alias Agentic.Workflows

  @impl true
  def update(assigns, socket) do
    # First time mount or workflow changed - set up defaults
    socket =
      socket
      |> assign(:workflow, assigns.workflow)
      |> assign_new(:test_cases, fn -> Workflows.list_test_cases(assigns.workflow) end)
      |> assign_new(:selected_test_case, fn -> nil end)
      |> assign_new(:test_input, fn -> "{}" end)
      |> assign_new(:dry_run, fn -> true end)
      |> assign_new(:running, fn -> false end)
      |> assign_new(:results, fn -> nil end)
      |> assign_new(:error, fn -> nil end)
      |> assign_new(:show_save_modal, fn -> false end)
      |> assign_new(:new_test_name, fn -> "" end)

    # Handle results pushed from parent via send_update
    socket =
      if Map.has_key?(assigns, :results) do
        assign(socket, results: assigns.results, running: false, error: nil)
      else
        socket
      end

    # Handle errors pushed from parent via send_update
    socket =
      if Map.has_key?(assigns, :error) do
        assign(socket, error: assigns.error, running: false, results: nil)
      else
        socket
      end

    {:ok, socket}
  end

  @impl true
  def handle_event("update_input", %{"test_input" => input}, socket) do
    {:noreply, assign(socket, :test_input, input)}
  end

  @impl true
  def handle_event("toggle_dry_run", _, socket) do
    {:noreply, assign(socket, :dry_run, !socket.assigns.dry_run)}
  end

  @impl true
  def handle_event("run_test", _, socket) do
    socket = assign(socket, :running, true)
    send(self(), {:run_workflow_test, socket.assigns.test_input, socket.assigns.dry_run})
    {:noreply, socket}
  end

  @impl true
  def handle_event("load_test_case", %{"id" => ""}, socket) do
    # Empty selection, just clear
    {:noreply, assign(socket, :selected_test_case, nil)}
  end

  @impl true
  def handle_event("load_test_case", %{"id" => id}, socket) do
    test_case = Workflows.get_test_case!(id)
    input_json = Jason.encode!(test_case.input_data, pretty: true)

    {:noreply,
     socket
     |> assign(:selected_test_case, test_case)
     |> assign(:test_input, input_json)}
  end

  @impl true
  def handle_event("show_save_modal", _, socket) do
    {:noreply, assign(socket, :show_save_modal, true)}
  end

  @impl true
  def handle_event("hide_save_modal", _, socket) do
    {:noreply, assign(socket, :show_save_modal, false)}
  end

  @impl true
  def handle_event("save_test_case", %{"name" => name}, socket) do
    case Jason.decode(socket.assigns.test_input) do
      {:ok, input_data} ->
        case Workflows.create_test_case(socket.assigns.workflow, %{
               name: name,
               input_data: input_data
             }) do
          {:ok, test_case} ->
            test_cases = [test_case | socket.assigns.test_cases]

            {:noreply,
             socket
             |> assign(:test_cases, test_cases)
             |> assign(:show_save_modal, false)
             |> assign(:new_test_name, "")}

          {:error, _} ->
            {:noreply, socket}
        end

      {:error, _} ->
        {:noreply, assign(socket, :error, "Invalid JSON")}
    end
  end

  @impl true
  def handle_event("delete_test_case", %{"id" => id}, socket) do
    test_case = Workflows.get_test_case!(id)
    {:ok, _} = Workflows.delete_test_case(test_case)
    test_cases = Enum.reject(socket.assigns.test_cases, &(&1.id == id))
    {:noreply, assign(socket, :test_cases, test_cases)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="h-full flex flex-col bg-base-200">
      <div class="p-4 border-b border-base-300">
        <h3 class="font-semibold">Test Workflow</h3>
      </div>

      <div class="flex-1 overflow-y-auto p-4 space-y-4">
        <!-- Saved Test Cases -->
        <%= if @test_cases != [] do %>
          <div>
            <label class="label"><span class="label-text">Saved Test Cases</span></label>
            <select
              class="select select-bordered select-sm w-full"
              phx-change="load_test_case"
              phx-target={@myself}
              name="id"
            >
              <option value="">Select a test case...</option>
              <%= for tc <- @test_cases do %>
                <option value={tc.id}>{tc.name}</option>
              <% end %>
            </select>
          </div>
        <% end %>
        
    <!-- Test Input -->
        <div>
          <label class="label"><span class="label-text">Test Input (JSON)</span></label>
          <textarea
            phx-change="update_input"
            phx-target={@myself}
            name="test_input"
            class="textarea textarea-bordered w-full font-mono text-sm"
            rows="8"
            phx-debounce="300"
          ><%= @test_input %></textarea>
        </div>
        
    <!-- Dry Run Toggle -->
        <div class="form-control">
          <label class="label cursor-pointer justify-start gap-3">
            <input
              type="checkbox"
              class="toggle toggle-primary"
              checked={@dry_run}
              phx-click="toggle_dry_run"
              phx-target={@myself}
            />
            <span class="label-text">Dry Run (simulate external calls)</span>
          </label>
        </div>
        
    <!-- Actions -->
        <div class="flex gap-2">
          <button
            phx-click="run_test"
            phx-target={@myself}
            class="btn btn-primary flex-1"
            disabled={@running}
          >
            <%= if @running do %>
              <span class="loading loading-spinner loading-sm"></span> Running...
            <% else %>
              <.icon name="hero-play" class="w-4 h-4" /> Run Test
            <% end %>
          </button>
          <button
            phx-click="show_save_modal"
            phx-target={@myself}
            class="btn btn-outline btn-sm"
            title="Save test case"
          >
            <.icon name="hero-bookmark" class="w-4 h-4" />
          </button>
        </div>
        
    <!-- Error -->
        <%= if @error do %>
          <div class="alert alert-error">
            <.icon name="hero-exclamation-circle" class="w-5 h-5" />
            <span>{@error}</span>
          </div>
        <% end %>
        
    <!-- Results -->
        <%= if @results do %>
          <div class="divider">Results</div>

          <%= if @results[:trace] do %>
            <div class="space-y-2">
              <%= for {node_id, node_name, status, output} <- @results.trace do %>
                <div class={"collapse collapse-arrow border #{if status == :ok, do: "border-success", else: "border-error"}"}>
                  <input type="checkbox" />
                  <div class="collapse-title flex items-center gap-2 py-2">
                    <%= if status == :ok do %>
                      <span class="badge badge-success badge-xs"></span>
                    <% else %>
                      <span class="badge badge-error badge-xs"></span>
                    <% end %>
                    <span class="font-medium text-sm">{node_name}</span>
                    <%= if output[:simulated] do %>
                      <span class="badge badge-warning badge-xs">simulated</span>
                    <% end %>
                  </div>
                  <div class="collapse-content">
                    <pre class="text-xs bg-base-300 p-2 rounded overflow-x-auto"><%= format_output(output) %></pre>
                  </div>
                </div>
              <% end %>
            </div>
          <% end %>

          <%= if @results[:result] do %>
            <div class="mt-4">
              <div class="text-sm font-medium mb-2">Final Output</div>
              <pre class="text-xs bg-base-300 p-3 rounded overflow-x-auto"><%= format_output(@results.result) %></pre>
            </div>
          <% end %>
        <% end %>
      </div>
      
    <!-- Save Modal -->
      <%= if @show_save_modal do %>
        <div class="modal modal-open">
          <div class="modal-box">
            <h3 class="font-bold text-lg">Save Test Case</h3>
            <form phx-submit="save_test_case" phx-target={@myself}>
              <div class="py-4">
                <input
                  type="text"
                  placeholder="Test case name"
                  class="input input-bordered w-full"
                  name="name"
                  required
                />
              </div>
              <div class="modal-action">
                <button
                  type="button"
                  class="btn btn-ghost"
                  phx-click="hide_save_modal"
                  phx-target={@myself}
                >
                  Cancel
                </button>
                <button type="submit" class="btn btn-primary">Save</button>
              </div>
            </form>
          </div>
          <div class="modal-backdrop" phx-click="hide_save_modal" phx-target={@myself}></div>
        </div>
      <% end %>
    </div>
    """
  end

  defp format_output(output) when is_map(output) do
    case Jason.encode(output, pretty: true) do
      {:ok, json} -> json
      {:error, _} -> inspect(output, pretty: true)
    end
  end

  defp format_output(output), do: inspect(output, pretty: true)
end
