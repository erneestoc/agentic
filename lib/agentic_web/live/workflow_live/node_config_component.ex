defmodule AgenticWeb.WorkflowLive.NodeConfigComponent do
  use AgenticWeb, :live_component

  alias Agentic.Workflows.NodeTypes

  @impl true
  def update(assigns, socket) do
    node = assigns.node
    node_def = NodeTypes.get(node.type)

    {:ok,
     socket
     |> assign(:node, node)
     |> assign(:node_def, node_def)
     |> assign(:config, node.config || %{})}
  end

  @impl true
  def handle_event("update_config", %{"config" => config}, socket) do
    send(self(), {:update_node_config, config})
    {:noreply, assign(socket, :config, config)}
  end

  @impl true
  def handle_event("delete_node", _, socket) do
    send(self(), {:delete_node, socket.assigns.node.id})
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <div class="mb-4">
        <label class="label">
          <span class="label-text font-medium">Node Name</span>
        </label>
        <input
          type="text"
          value={@node.name}
          class="input input-bordered input-sm w-full"
          disabled
        />
      </div>

      <div class="mb-4">
        <label class="label">
          <span class="label-text font-medium">Type</span>
        </label>
        <div class="badge badge-outline"><%= @node.type %></div>
      </div>

      <%= if @node_def && @node_def[:config_schema] do %>
        <form phx-change="update_config" phx-target={@myself}>
          <%= for {key, field_config} <- @node_def.config_schema do %>
            <div class="mb-4">
              <label class="label">
                <span class="label-text font-medium"><%= format_label(key) %></span>
              </label>
              <%= render_field(key, field_config, @config) %>
            </div>
          <% end %>
        </form>
      <% else %>
        <div class="text-sm text-gray-500">No configuration available for this node type.</div>
      <% end %>

      <div class="divider"></div>

      <div class="flex gap-2">
        <button
          phx-click="delete_node"
          phx-target={@myself}
          class="btn btn-error btn-sm flex-1"
          data-confirm="Are you sure you want to delete this node?"
        >
          Delete Node
        </button>
      </div>
    </div>
    """
  end

  defp render_field(key, %{type: :string} = config, current_config) do
    assigns = %{
      key: key,
      value: Map.get(current_config, to_string(key)) || Map.get(current_config, key) || config[:default] || "",
      placeholder: config[:description] || ""
    }

    ~H"""
    <input
      type="text"
      name={"config[#{@key}]"}
      value={@value}
      placeholder={@placeholder}
      class="input input-bordered input-sm w-full"
    />
    """
  end

  defp render_field(key, %{type: :textarea} = config, current_config) do
    assigns = %{
      key: key,
      value: Map.get(current_config, to_string(key)) || Map.get(current_config, key) || config[:default] || "",
      placeholder: config[:description] || ""
    }

    ~H"""
    <textarea
      name={"config[#{@key}]"}
      placeholder={@placeholder}
      class="textarea textarea-bordered textarea-sm w-full"
      rows="4"
    ><%= @value %></textarea>
    """
  end

  defp render_field(key, %{type: :number} = config, current_config) do
    assigns = %{
      key: key,
      value: Map.get(current_config, to_string(key)) || Map.get(current_config, key) || config[:default] || ""
    }

    ~H"""
    <input
      type="number"
      name={"config[#{@key}]"}
      value={@value}
      class="input input-bordered input-sm w-full"
    />
    """
  end

  defp render_field(key, %{type: :boolean} = config, current_config) do
    assigns = %{
      key: key,
      checked: Map.get(current_config, to_string(key)) || Map.get(current_config, key) || config[:default] || false
    }

    ~H"""
    <input type="hidden" name={"config[#{@key}]"} value="false" />
    <input
      type="checkbox"
      name={"config[#{@key}]"}
      value="true"
      checked={@checked}
      class="toggle toggle-primary"
    />
    """
  end

  defp render_field(key, %{type: :select, options: options} = config, current_config) do
    assigns = %{
      key: key,
      value: Map.get(current_config, to_string(key)) || Map.get(current_config, key) || config[:default],
      options: options
    }

    ~H"""
    <select name={"config[#{@key}]"} class="select select-bordered select-sm w-full">
      <%= for option <- @options do %>
        <option value={option} selected={option == @value}><%= option %></option>
      <% end %>
    </select>
    """
  end

  defp render_field(key, %{type: :select, dynamic: _dynamic} = config, current_config) do
    # Dynamic selects would fetch options from the database
    # For now, show a text input
    assigns = %{
      key: key,
      value: Map.get(current_config, to_string(key)) || Map.get(current_config, key) || config[:default] || ""
    }

    ~H"""
    <input
      type="text"
      name={"config[#{@key}]"}
      value={@value}
      placeholder="Enter ID"
      class="input input-bordered input-sm w-full"
    />
    """
  end

  defp render_field(key, %{type: :json} = config, current_config) do
    value = Map.get(current_config, to_string(key)) || Map.get(current_config, key) || config[:default] || %{}
    json_value = if is_binary(value), do: value, else: Jason.encode!(value, pretty: true)

    assigns = %{
      key: key,
      value: json_value,
      description: config[:description] || ""
    }

    ~H"""
    <textarea
      name={"config[#{@key}]"}
      placeholder={@description}
      class="textarea textarea-bordered textarea-sm w-full font-mono text-xs"
      rows="6"
    ><%= @value %></textarea>
    """
  end

  defp render_field(key, %{type: :code} = config, current_config) do
    assigns = %{
      key: key,
      value: Map.get(current_config, to_string(key)) || Map.get(current_config, key) || "",
      language: config[:language] || "javascript"
    }

    ~H"""
    <textarea
      name={"config[#{@key}]"}
      placeholder={"Enter #{@language} code"}
      class="textarea textarea-bordered textarea-sm w-full font-mono text-xs"
      rows="8"
    ><%= @value %></textarea>
    """
  end

  defp render_field(key, _config, current_config) do
    assigns = %{
      key: key,
      value: Map.get(current_config, to_string(key)) || Map.get(current_config, key) || ""
    }

    ~H"""
    <input
      type="text"
      name={"config[#{@key}]"}
      value={@value}
      class="input input-bordered input-sm w-full"
    />
    """
  end

  defp format_label(key) when is_atom(key) do
    key
    |> to_string()
    |> String.replace("_", " ")
    |> String.capitalize()
  end

  defp format_label(key), do: key
end
