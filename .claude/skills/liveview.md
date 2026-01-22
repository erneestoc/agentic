# Skill: Create Phoenix LiveView

## When to Use
When the user asks to create a new page, dashboard, form, or interactive UI component.

## Instructions

### 1. Create LiveView Module

Location: `lib/agentic_web/live/<feature>_live/<action>.ex`

```elixir
defmodule AgenticWeb.FeatureLive.Index do
  use AgenticWeb, :live_view

  alias Agentic.ContextName
  alias Agentic.ContextName.Schema

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Feature List")
     |> stream(:items, ContextName.list_schemas(socket.assigns.current_scope))}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :index, _params) do
    socket
  end

  defp apply_action(socket, :new, _params) do
    socket
    |> assign(:item, %Schema{})
    |> assign(:form, to_form(ContextName.change_schema(%Schema{})))
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    item = ContextName.get_schema!(id)

    socket
    |> assign(:item, item)
    |> assign(:form, to_form(ContextName.change_schema(item)))
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    item = ContextName.get_schema!(id)
    {:ok, _} = ContextName.delete_schema(item)

    {:noreply, stream_delete(socket, :items, item)}
  end

  @impl true
  def handle_event("validate", %{"schema" => params}, socket) do
    changeset =
      socket.assigns.item
      |> ContextName.change_schema(params)
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :form, to_form(changeset))}
  end

  @impl true
  def handle_event("save", %{"schema" => params}, socket) do
    save_item(socket, socket.assigns.live_action, params)
  end

  defp save_item(socket, :new, params) do
    case ContextName.create_schema(socket.assigns.current_scope, params) do
      {:ok, item} ->
        {:noreply,
         socket
         |> put_flash(:info, "Created successfully")
         |> push_navigate(to: ~p"/feature/#{item}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  defp save_item(socket, :edit, params) do
    case ContextName.update_schema(socket.assigns.item, params) do
      {:ok, item} ->
        {:noreply,
         socket
         |> put_flash(:info, "Updated successfully")
         |> push_navigate(to: ~p"/feature/#{item}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.header>
      Features
      <:actions>
        <.link patch={~p"/feature/new"}>
          <.button>New Feature</.button>
        </.link>
      </:actions>
    </.header>

    <.table id="items" rows={@streams.items} row_click={fn {_id, item} -> JS.navigate(~p"/feature/#{item}") end}>
      <:col :let={{_id, item}} label="Name">{item.name}</:col>
      <:col :let={{_id, item}} label="Status">{item.status}</:col>
      <:action :let={{_id, item}}>
        <.link patch={~p"/feature/#{item}/edit"}>Edit</.link>
      </:action>
      <:action :let={{id, item}}>
        <.link phx-click={JS.push("delete", value: %{id: item.id})} data-confirm="Are you sure?">
          Delete
        </.link>
      </:action>
    </.table>

    <.modal :if={@live_action in [:new, :edit]} id="item-modal" show on_cancel={JS.patch(~p"/feature")}>
      <.header>
        {@live_action == :new && "New Feature" || "Edit Feature"}
      </.header>

      <.form for={@form} id="item-form" phx-change="validate" phx-submit="save">
        <.input field={@form[:name]} type="text" label="Name" />
        <.input field={@form[:status]} type="select" label="Status" options={[:draft, :active, :archived]} />

        <:actions>
          <.button type="submit" phx-disable-with="Saving...">Save</.button>
        </:actions>
      </.form>
    </.modal>
    """
  end
end
```

### 2. Add Routes

In `lib/agentic_web/router.ex`:

```elixir
scope "/", AgenticWeb do
  pipe_through [:browser, :require_authenticated_user]

  live "/feature", FeatureLive.Index, :index
  live "/feature/new", FeatureLive.Index, :new
  live "/feature/:id", FeatureLive.Show, :show
  live "/feature/:id/edit", FeatureLive.Index, :edit
end
```

### 3. Real-time Updates with PubSub

```elixir
def mount(_params, _session, socket) do
  if connected?(socket) do
    Agentic.PubSub.subscribe("feature:#{socket.assigns.current_scope.id}")
  end

  {:ok, socket}
end

@impl true
def handle_info({:item_created, item}, socket) do
  {:noreply, stream_insert(socket, :items, item, at: 0)}
end

@impl true
def handle_info({:item_updated, item}, socket) do
  {:noreply, stream_insert(socket, :items, item)}
end

@impl true
def handle_info({:item_deleted, item}, socket) do
  {:noreply, stream_delete(socket, :items, item)}
end
```

## Key Conventions

1. **Use streams** for lists that update frequently
2. **Subscribe to PubSub** only when `connected?(socket)`
3. **Use `push_navigate`** for redirects, `push_patch`** for same LiveView
4. **Validate on change**, save on submit
5. **Use assigns for simple state**, streams for collections
6. **Handle all live_action cases** in `handle_params`
