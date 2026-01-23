defmodule AgenticWeb.TemplateBrowserLive do
  @moduledoc """
  LiveView for browsing and cloning workflow templates.
  Displays templates organized by category with search and filter capabilities.
  """
  use AgenticWeb, :live_view

  alias Agentic.Workflows
  alias Agentic.Workflows.WorkflowTemplates

  @impl true
  def mount(_params, _session, socket) do
    templates = WorkflowTemplates.all()
    categories = WorkflowTemplates.categories()
    featured = WorkflowTemplates.featured()

    {:ok,
     socket
     |> assign(:page_title, "Workflow Templates")
     |> assign(:templates, templates)
     |> assign(:categories, categories)
     |> assign(:featured, featured)
     |> assign(:selected_category, nil)
     |> assign(:search, "")}
  end

  @impl true
  def handle_event("filter_category", %{"category" => category}, socket) do
    category = if category == "", do: nil, else: String.to_existing_atom(category)
    {:noreply, assign(socket, :selected_category, category)}
  end

  @impl true
  def handle_event("search", %{"search" => search}, socket) do
    {:noreply, assign(socket, :search, search)}
  end

  @impl true
  def handle_event("clone_template", %{"template_id" => template_id}, socket) do
    template = WorkflowTemplates.get(template_id)

    case Workflows.clone_workflow(socket.assigns.current_organization, template) do
      {:ok, workflow} ->
        {:noreply,
         socket
         |> put_flash(:info, "Workflow created from template")
         |> push_navigate(to: ~p"/workflows/#{workflow.id}/builder")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to create workflow")}
    end
  end

  defp filtered_templates(templates, category, search) do
    templates
    |> filter_by_category(category)
    |> filter_by_search(search)
  end

  defp filter_by_category(templates, nil), do: templates

  defp filter_by_category(templates, category) do
    Enum.filter(templates, &(&1.category == category))
  end

  defp filter_by_search(templates, ""), do: templates

  defp filter_by_search(templates, search) do
    search = String.downcase(search)

    Enum.filter(templates, fn t ->
      String.contains?(String.downcase(t.name), search) ||
        String.contains?(String.downcase(t.description), search)
    end)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto p-6">
      <div class="flex justify-between items-center mb-6">
        <div>
          <h1 class="text-2xl font-bold">Workflow Templates</h1>
          <p class="text-base-content/60">Start with a pre-built workflow and customize it</p>
        </div>
        <.link navigate={~p"/workflows"} class="btn btn-ghost">
          <.icon name="hero-arrow-left" class="w-4 h-4" /> Back to Workflows
        </.link>
      </div>

      <!-- Filters -->
      <div class="flex gap-4 mb-6">
        <div class="flex-1">
          <input
            type="text"
            placeholder="Search templates..."
            value={@search}
            phx-keyup="search"
            phx-value-search={@search}
            phx-debounce="300"
            name="search"
            class="input input-bordered w-full max-w-xs"
          />
        </div>
        <select class="select select-bordered" phx-change="filter_category" name="category">
          <option value="">All Categories</option>
          <%= for {key, cat} <- @categories do %>
            <option value={key} selected={@selected_category == key}><%= cat.label %></option>
          <% end %>
        </select>
      </div>

      <!-- Featured Templates -->
      <%= if @selected_category == nil && @search == "" do %>
        <div class="mb-8">
          <h2 class="text-lg font-semibold mb-4">Featured Templates</h2>
          <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
            <%= for template <- @featured do %>
              <.template_card template={template} categories={@categories} featured={true} />
            <% end %>
          </div>
        </div>
      <% end %>

      <!-- All Templates -->
      <div>
        <h2 class="text-lg font-semibold mb-4">
          <%= if @selected_category, do: @categories[@selected_category].label, else: "All Templates" %>
        </h2>
        <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
          <%= for template <- filtered_templates(@templates, @selected_category, @search) do %>
            <.template_card template={template} categories={@categories} />
          <% end %>
        </div>
        <%= if Enum.empty?(filtered_templates(@templates, @selected_category, @search)) do %>
          <div class="text-center py-12 text-base-content/60">
            <.icon name="hero-magnifying-glass" class="w-12 h-12 mx-auto mb-4 opacity-50" />
            <p>No templates found matching your criteria</p>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  attr :template, :map, required: true
  attr :categories, :map, required: true
  attr :featured, :boolean, default: false

  defp template_card(assigns) do
    ~H"""
    <div class={"card bg-base-100 border border-base-300 hover:border-primary transition-colors #{if @featured, do: "ring-2 ring-primary/20", else: ""}"}>
      <div class="card-body">
        <div class="flex justify-between items-start">
          <h3 class="card-title text-base"><%= @template.name %></h3>
          <span class="badge badge-outline badge-sm"><%= @categories[@template.category].label %></span>
        </div>
        <p class="text-sm text-base-content/70"><%= @template.description %></p>
        <div class="text-xs text-base-content/50">
          <%= length(@template.nodes) %> nodes
        </div>
        <div class="card-actions justify-end mt-2">
          <button
            phx-click="clone_template"
            phx-value-template_id={@template.id}
            class="btn btn-primary btn-sm"
          >
            Use Template
          </button>
        </div>
      </div>
    </div>
    """
  end
end
