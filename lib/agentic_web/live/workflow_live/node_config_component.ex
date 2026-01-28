defmodule AgenticWeb.WorkflowLive.NodeConfigComponent do
  @moduledoc """
  Live component for configuring workflow nodes.

  Features:
  - Grouped collapsible sections (Basic, Model Settings, Advanced, Error Handling)
  - Pre-filled config templates for quick setup
  - Contextual defaults based on upstream node types
  - Inline validation with error summary
  """
  use AgenticWeb, :live_component

  alias Agentic.Workflows.NodeTypes
  alias Agentic.Workflows.NodeConfigTemplates
  alias AgenticWeb.WorkflowLive.VariablePickerComponent

  @impl true
  def update(assigns, socket) do
    node = assigns.node
    node_def = NodeTypes.get(node.type)
    templates = NodeConfigTemplates.for_node_type(node.type)
    agents = Map.get(assigns, :agents, [])
    prior_node_type = Map.get(assigns, :prior_node_type)
    upstream_variables = Map.get(assigns, :upstream_variables, [])

    # Apply contextual defaults if config is empty
    {config, defaults_applied} =
      maybe_apply_contextual_defaults(
        node.config || %{},
        node.type,
        prior_node_type
      )

    # Group fields by their :group value
    grouped_fields = group_fields(node_def[:config_schema])

    {:ok,
     socket
     |> assign(:node, node)
     |> assign(:node_def, node_def)
     |> assign(:templates, templates)
     |> assign(:grouped_fields, grouped_fields)
     |> assign(:config, config)
     |> assign(:defaults_applied, defaults_applied)
     |> assign(:prior_node_type, prior_node_type)
     |> assign(:upstream_variables, upstream_variables)
     |> assign(:errors, %{})
     |> assign(:agents, agents)}
  end

  @impl true
  def handle_event("update_config", %{"config" => config}, socket) do
    send(self(), {:update_node_config, config})
    {:noreply, assign(socket, :config, config)}
  end

  @impl true
  def handle_event("apply_template", %{"template_id" => id}, socket) do
    template = Enum.find(socket.assigns.templates, &(&1.id == id))

    if template do
      # Merge template config into current config (template values override)
      config = Map.merge(socket.assigns.config, stringify_keys(template.config))
      send(self(), {:update_node_config, config})
      {:noreply, assign(socket, :config, config)}
    else
      {:noreply, socket}
    end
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
        <div class="badge badge-outline">{@node.type}</div>
      </div>

      <%= if @templates != [] do %>
        <div class="mb-4">
          <label class="label">
            <span class="label-text font-medium">Quick Setup Template</span>
          </label>
          <select
            phx-change="apply_template"
            phx-target={@myself}
            name="template_id"
            class="select select-bordered select-sm w-full"
          >
            <option value="">Select a template...</option>
            <%= for template <- @templates do %>
              <option value={template.id} title={template.description}>
                {template.name} - {template.description}
              </option>
            <% end %>
          </select>
        </div>
      <% end %>

      <%= if @defaults_applied do %>
        <div class="alert alert-info alert-sm mb-4">
          <svg
            xmlns="http://www.w3.org/2000/svg"
            fill="none"
            viewBox="0 0 24 24"
            class="stroke-current shrink-0 w-5 h-5"
          >
            <path
              stroke-linecap="round"
              stroke-linejoin="round"
              stroke-width="2"
              d="M13 16h-1v-4h-1m1-4h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z"
            >
            </path>
          </svg>
          <span class="text-xs">Defaults configured for {format_node_type(@defaults_applied)}</span>
        </div>
      <% end %>

      <%= if @node_def && @node_def[:config_schema] do %>
        <form phx-change="update_config" phx-target={@myself}>
          <%= if length(@grouped_fields) > 1 do %>
            <!-- Grouped accordion layout -->
            <div class="join join-vertical w-full">
              <%= for {{group, fields}, index} <- Enum.with_index(@grouped_fields) do %>
                <div class="collapse collapse-arrow join-item border border-base-300">
                  <input
                    type="radio"
                    name="config-accordion"
                    checked={index == 0}
                  />
                  <div class="collapse-title font-medium text-sm bg-base-200">
                    {format_group_name(group)}
                  </div>
                  <div class="collapse-content bg-base-100">
                    <div class="pt-2">
                      <%= for {key, field_config} <- fields do %>
                        <div class="mb-4">
                          <label class="label">
                            <span class="label-text font-medium">
                              {field_config[:label] || format_label(key)}
                            </span>
                          </label>
                          <%= if field_config[:description] do %>
                            <p class="text-xs text-base-content/60 mb-1">
                              {field_config[:description]}
                            </p>
                          <% end %>
                          {render_field(key, field_config, @config, @agents, @upstream_variables)}
                          <%= if @errors[key] do %>
                            <p class="text-xs text-error mt-1">{@errors[key]}</p>
                          <% end %>
                        </div>
                      <% end %>
                    </div>
                  </div>
                </div>
              <% end %>
            </div>
          <% else %>
            <!-- Flat layout for single group -->
            <%= for {_group, fields} <- @grouped_fields do %>
              <%= for {key, field_config} <- fields do %>
                <div class="mb-4">
                  <label class="label">
                    <span class="label-text font-medium">
                      {field_config[:label] || format_label(key)}
                    </span>
                  </label>
                  <%= if field_config[:description] do %>
                    <p class="text-xs text-base-content/60 mb-1">{field_config[:description]}</p>
                  <% end %>
                  {render_field(key, field_config, @config, @agents, @upstream_variables)}
                  <%= if @errors[key] do %>
                    <p class="text-xs text-error mt-1">{@errors[key]}</p>
                  <% end %>
                </div>
              <% end %>
            <% end %>
          <% end %>
        </form>

        <%= if map_size(@errors) > 0 do %>
          <div class="alert alert-error alert-sm mt-4">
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
            <div>
              <div class="font-medium text-xs">Please fix the following errors:</div>
              <ul class="text-xs mt-1">
                <%= for {field, message} <- @errors do %>
                  <li>{format_label(field)}: {message}</li>
                <% end %>
              </ul>
            </div>
          </div>
        <% end %>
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

  # Apply contextual defaults if config is empty
  defp maybe_apply_contextual_defaults(config, _node_type, nil), do: {config, nil}

  defp maybe_apply_contextual_defaults(config, node_type, prior_node_type) do
    if empty_config?(config) do
      defaults = NodeTypes.contextual_defaults(node_type, prior_node_type)

      if defaults != %{} do
        {Map.merge(config, stringify_keys(defaults)), prior_node_type}
      else
        {config, nil}
      end
    else
      {config, nil}
    end
  end

  defp empty_config?(nil), do: true
  defp empty_config?(config) when config == %{}, do: true
  defp empty_config?(_), do: false

  defp stringify_keys(map) when is_map(map) do
    Map.new(map, fn {k, v} -> {to_string(k), v} end)
  end

  # Group fields by their :group attribute, sorted by group priority
  defp group_fields(nil), do: []

  defp group_fields(config_schema) do
    config_schema
    |> Enum.group_by(fn {_key, field} -> field[:group] || :basic end)
    |> Enum.sort_by(fn {group, _} ->
      Enum.find_index([:basic, :model, :advanced, :error_handling], &(&1 == group)) || 99
    end)
    |> Enum.map(fn {group, fields} ->
      # Sort fields within group by their original order (or alphabetically)
      sorted_fields = Enum.sort_by(fields, fn {key, _} -> to_string(key) end)
      {group, sorted_fields}
    end)
  end

  defp format_group_name(:basic), do: "Basic"
  defp format_group_name(:model), do: "Model Settings"
  defp format_group_name(:advanced), do: "Advanced"
  defp format_group_name(:error_handling), do: "Error Handling"

  defp format_group_name(other),
    do: other |> to_string() |> String.replace("_", " ") |> String.capitalize()

  defp format_node_type(type) do
    type
    |> String.replace("_", " ")
    |> String.split()
    |> Enum.map(&String.capitalize/1)
    |> Enum.join(" ")
  end

  defp render_field(key, %{type: :string} = config, current_config, _agents, upstream_variables) do
    raw_value =
      Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
        config[:default] || ""

    value =
      case raw_value do
        v when is_map(v) -> Jason.encode!(v)
        v when is_list(v) -> Jason.encode!(v)
        v -> v
      end

    assigns = %{
      key: key,
      value: value,
      placeholder: config[:placeholder] || "",
      upstream_variables: upstream_variables
    }

    ~H"""
    <div class="flex gap-1">
      <input
        type="text"
        name={"config[#{@key}]"}
        value={@value}
        placeholder={@placeholder}
        class="input input-bordered input-sm flex-1"
        phx-debounce="300"
      />
      <%= if @upstream_variables != [] do %>
        <.live_component
          module={VariablePickerComponent}
          id={"var-picker-#{@key}"}
          variables={@upstream_variables}
          field_id={@key}
        />
      <% end %>
    </div>
    """
  end

  defp render_field(key, %{type: :text} = config, current_config, _agents, upstream_variables) do
    raw_value =
      Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
        config[:default] || ""

    value =
      case raw_value do
        v when is_map(v) -> Jason.encode!(v)
        v when is_list(v) -> Jason.encode!(v)
        v -> v
      end

    assigns = %{
      key: key,
      value: value,
      placeholder: config[:placeholder] || "",
      upstream_variables: upstream_variables
    }

    ~H"""
    <div class="flex gap-1">
      <input
        type="text"
        name={"config[#{@key}]"}
        value={@value}
        placeholder={@placeholder}
        class="input input-bordered input-sm flex-1"
        phx-debounce="300"
      />
      <%= if @upstream_variables != [] do %>
        <.live_component
          module={VariablePickerComponent}
          id={"var-picker-#{@key}"}
          variables={@upstream_variables}
          field_id={@key}
        />
      <% end %>
    </div>
    """
  end

  defp render_field(key, %{type: :textarea} = config, current_config, _agents, upstream_variables) do
    raw_value =
      Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
        config[:default] || ""

    value =
      case raw_value do
        v when is_map(v) -> Jason.encode!(v, pretty: true)
        v when is_list(v) -> Jason.encode!(v, pretty: true)
        v -> v
      end

    assigns = %{
      key: key,
      value: value,
      placeholder: config[:placeholder] || "",
      upstream_variables: upstream_variables
    }

    ~H"""
    <div class="flex flex-col gap-1">
      <div class="flex justify-end">
        <%= if @upstream_variables != [] do %>
          <.live_component
            module={VariablePickerComponent}
            id={"var-picker-#{@key}"}
            variables={@upstream_variables}
            field_id={@key}
          />
        <% end %>
      </div>
      <textarea
        name={"config[#{@key}]"}
        placeholder={@placeholder}
        class="textarea textarea-bordered textarea-sm w-full"
        rows="4"
        phx-debounce="300"
      ><%= @value %></textarea>
    </div>
    """
  end

  defp render_field(key, %{type: :number} = config, current_config, _agents, _upstream_variables) do
    assigns = %{
      key: key,
      value:
        Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
          config[:default] || "",
      min: config[:min],
      max: config[:max],
      step: config[:step]
    }

    ~H"""
    <input
      type="number"
      name={"config[#{@key}]"}
      value={@value}
      min={@min}
      max={@max}
      step={@step}
      class="input input-bordered input-sm w-full"
      phx-debounce="300"
    />
    """
  end

  defp render_field(key, %{type: :boolean} = config, current_config, _agents, _upstream_variables) do
    assigns = %{
      key: key,
      checked:
        Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
          config[:default] || false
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

  defp render_field(
         key,
         %{type: :select, options: options} = config,
         current_config,
         _agents,
         _upstream_variables
       ) do
    assigns = %{
      key: key,
      value:
        Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
          config[:default],
      options: options
    }

    ~H"""
    <select name={"config[#{@key}]"} class="select select-bordered select-sm w-full">
      <%= for option <- @options do %>
        <%= if is_map(option) do %>
          <option value={option.value} selected={option.value == @value}>{option.label}</option>
        <% else %>
          <option value={option} selected={option == @value}>{option}</option>
        <% end %>
      <% end %>
    </select>
    """
  end

  defp render_field(
         key,
         %{type: :select, dynamic: :agents} = config,
         current_config,
         agents,
         _upstream_variables
       ) do
    assigns = %{
      key: key,
      value:
        Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
          config[:default] || "",
      agents: agents
    }

    ~H"""
    <div class="flex gap-2">
      <select name={"config[#{@key}]"} class="select select-bordered select-sm flex-1">
        <option value="">Select an assistant...</option>
        <%= for agent <- @agents do %>
          <option value={agent.id} selected={agent.id == @value}>
            {agent.name}
          </option>
        <% end %>
      </select>
      <button
        type="button"
        phx-click="show_agent_modal"
        class="btn btn-sm btn-outline btn-primary"
        title="Create new assistant"
      >
        <svg
          xmlns="http://www.w3.org/2000/svg"
          class="w-4 h-4"
          fill="none"
          viewBox="0 0 24 24"
          stroke="currentColor"
        >
          <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 4v16m8-8H4" />
        </svg>
      </button>
    </div>
    """
  end

  defp render_field(
         key,
         %{type: :select, dynamic: _dynamic} = config,
         current_config,
         _agents,
         _upstream_variables
       ) do
    # Other dynamic selects - show a text input for now
    raw_value =
      Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
        config[:default] || ""

    value =
      case raw_value do
        v when is_map(v) -> Jason.encode!(v)
        v when is_list(v) -> Jason.encode!(v)
        v -> v
      end

    assigns = %{
      key: key,
      value: value,
      placeholder: config[:placeholder] || "Enter ID"
    }

    ~H"""
    <input
      type="text"
      name={"config[#{@key}]"}
      value={@value}
      placeholder={@placeholder}
      class="input input-bordered input-sm w-full"
      phx-debounce="300"
    />
    """
  end

  defp render_field(
         key,
         %{type: :credential} = config,
         current_config,
         _agents,
         _upstream_variables
       ) do
    raw_value =
      Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
        config[:default] || ""

    value =
      case raw_value do
        v when is_map(v) -> Jason.encode!(v)
        v when is_list(v) -> Jason.encode!(v)
        v -> v
      end

    assigns = %{
      key: key,
      value: value,
      placeholder: config[:placeholder] || "Enter credential ID"
    }

    ~H"""
    <input
      type="text"
      name={"config[#{@key}]"}
      value={@value}
      placeholder={@placeholder}
      class="input input-bordered input-sm w-full"
      phx-debounce="300"
    />
    """
  end

  defp render_field(key, %{type: :json} = config, current_config, _agents, _upstream_variables) do
    value =
      Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
        config[:default] || %{}

    json_value = if is_binary(value), do: value, else: Jason.encode!(value, pretty: true)

    assigns = %{
      key: key,
      value: json_value,
      placeholder: config[:placeholder] || ""
    }

    ~H"""
    <textarea
      name={"config[#{@key}]"}
      placeholder={@placeholder}
      class="textarea textarea-bordered textarea-sm w-full font-mono text-xs"
      rows="6"
      phx-debounce="300"
    ><%= @value %></textarea>
    """
  end

  defp render_field(key, %{type: :code} = config, current_config, _agents, _upstream_variables) do
    raw_value = Map.get(current_config, to_string(key)) || Map.get(current_config, key) || ""

    value =
      case raw_value do
        v when is_map(v) -> Jason.encode!(v, pretty: true)
        v when is_list(v) -> Jason.encode!(v, pretty: true)
        v -> v
      end

    assigns = %{
      key: key,
      value: value,
      language: config[:language] || "javascript"
    }

    ~H"""
    <textarea
      name={"config[#{@key}]"}
      placeholder={"Enter #{@language} code"}
      class="textarea textarea-bordered textarea-sm w-full font-mono text-xs"
      rows="8"
      phx-debounce="300"
    ><%= @value %></textarea>
    """
  end

  defp render_field(
         key,
         %{type: :keyvalue} = config,
         current_config,
         _agents,
         _upstream_variables
       ) do
    value =
      Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
        config[:default] || %{}

    json_value = if is_binary(value), do: value, else: Jason.encode!(value, pretty: true)

    assigns = %{
      key: key,
      value: json_value,
      placeholder: config[:placeholder] || "Enter key-value pairs as JSON"
    }

    ~H"""
    <textarea
      name={"config[#{@key}]"}
      placeholder={@placeholder}
      class="textarea textarea-bordered textarea-sm w-full font-mono text-xs"
      rows="4"
      phx-debounce="300"
    ><%= @value %></textarea>
    """
  end

  defp render_field(key, %{type: :tags} = config, current_config, _agents, _upstream_variables) do
    value =
      Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
        config[:default] || []

    # Convert list to comma-separated string for input
    string_value =
      case value do
        v when is_list(v) -> Enum.join(v, ", ")
        v when is_binary(v) -> v
        _ -> ""
      end

    assigns = %{
      key: key,
      value: string_value,
      placeholder: config[:placeholder] || "Enter values separated by commas"
    }

    ~H"""
    <input
      type="text"
      name={"config[#{@key}]"}
      value={@value}
      placeholder={@placeholder}
      class="input input-bordered input-sm w-full"
      phx-debounce="300"
    />
    """
  end

  defp render_field(
         key,
         %{type: :multiselect} = config,
         current_config,
         _agents,
         _upstream_variables
       ) do
    value =
      Map.get(current_config, to_string(key)) || Map.get(current_config, key) ||
        config[:default] || []

    # Convert list to comma-separated string for input
    string_value =
      case value do
        v when is_list(v) -> Enum.join(v, ", ")
        v when is_binary(v) -> v
        _ -> ""
      end

    assigns = %{
      key: key,
      value: string_value,
      placeholder: config[:placeholder] || "Enter values separated by commas"
    }

    ~H"""
    <input
      type="text"
      name={"config[#{@key}]"}
      value={@value}
      placeholder={@placeholder}
      class="input input-bordered input-sm w-full"
      phx-debounce="300"
    />
    """
  end

  defp render_field(key, _config, current_config, _agents, _upstream_variables) do
    raw_value = Map.get(current_config, to_string(key)) || Map.get(current_config, key) || ""

    # Convert maps to JSON strings for display
    value =
      case raw_value do
        v when is_map(v) -> Jason.encode!(v, pretty: true)
        v when is_list(v) -> Jason.encode!(v, pretty: true)
        v -> v
      end

    assigns = %{
      key: key,
      value: value
    }

    ~H"""
    <input
      type="text"
      name={"config[#{@key}]"}
      value={@value}
      class="input input-bordered input-sm w-full"
      phx-debounce="300"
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
