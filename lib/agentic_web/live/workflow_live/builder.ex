defmodule AgenticWeb.WorkflowLive.Builder do
  use AgenticWeb, :live_view

  alias Agentic.Workflows
  alias Agentic.Workflows.NodeTypes
  alias Agentic.Workflows.Executor
  alias Agentic.Agents
  alias Agentic.Agents.Agent
  alias Agentic.Accounts
  alias Agentic.Conversations
  alias Agentic.NLBuilder.Agent, as: NLBuilderAgent

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    workflow = Workflows.get_workflow_with_graph!(id)
    organization = Accounts.get_organization!(workflow.organization_id)
    agents = Agents.list_agents(organization)

    if connected?(socket) do
      Workflows.subscribe(workflow.id)
    end

    # Get node types organized by category with category metadata
    node_types_by_category =
      NodeTypes.category_order()
      |> Enum.map(fn cat ->
        category_meta = NodeTypes.categories()[cat]
        types = NodeTypes.for_category(cat)
        {cat, category_meta, types}
      end)

    {:ok,
     socket
     |> assign(:page_title, workflow.name)
     |> assign(:workflow, workflow)
     |> assign(:organization, organization)
     |> assign(:agents, agents)
     |> assign(:nodes, workflow.nodes)
     |> assign(:edges, workflow.edges)
     |> assign(:node_types_by_category, node_types_by_category)
     |> assign(:selected_node, nil)
     |> assign(:upstream_variables, [])
     |> assign(:show_node_config, false)
     |> assign(:show_agent_modal, false)
     |> assign(:show_version_history, false)
     |> assign(:show_test_panel, false)
     |> assign(:show_chat_panel, false)
     |> assign(:show_keyboard_help, false)
     |> assign(:agent_changeset, Agents.change_agent(%Agent{}))
     |> assign(:node_search, "")}
  end

  @impl true
  def handle_event("nodes_change", %{"nodes" => nodes_data}, socket) do
    # Update node positions from React Flow
    Enum.each(nodes_data, fn node_data ->
      if node = find_node(socket.assigns.nodes, node_data["id"]) do
        Workflows.update_node_position(
          node,
          node_data["position"]["x"],
          node_data["position"]["y"]
        )
      end
    end)

    {:noreply, socket}
  end

  @impl true
  def handle_event("edges_change", %{"edges" => edges_data}, socket) do
    # Handle edge changes - currently we just track additions
    {:noreply, assign(socket, :edges_data, edges_data)}
  end

  @impl true
  def handle_event("connect", %{"source" => source_id, "target" => target_id} = params, socket) do
    attrs = %{
      source_node_id: source_id,
      target_node_id: target_id,
      source_handle: params["sourceHandle"],
      target_handle: params["targetHandle"]
    }

    case Workflows.create_edge(socket.assigns.workflow, attrs) do
      {:ok, edge} ->
        edges = socket.assigns.edges ++ [edge]

        {:noreply,
         socket
         |> assign(:edges, edges)
         |> push_event("edge_added", %{edge: serialize_edge(edge)})}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Failed to create connection")}
    end
  end

  @impl true
  def handle_event("delete_edge", %{"id" => edge_id}, socket) do
    edge = Workflows.get_edge!(edge_id)
    {:ok, _} = Workflows.delete_edge(edge)

    edges = Enum.reject(socket.assigns.edges, &(&1.id == edge_id))

    {:noreply,
     socket
     |> assign(:edges, edges)
     |> push_event("edge_deleted", %{id: edge_id})}
  end

  @impl true
  def handle_event("add_node", %{"type" => type, "position" => position}, socket) do
    # Get default name and config from node type definitions
    default_name = NodeTypes.default_name(type)
    default_config = NodeTypes.default_config(type)

    attrs = %{
      type: type,
      name: default_name,
      position_x: position["x"],
      position_y: position["y"],
      config: default_config
    }

    case Workflows.create_node(socket.assigns.workflow, attrs) do
      {:ok, node} ->
        nodes = socket.assigns.nodes ++ [node]

        {:noreply,
         socket
         |> assign(:nodes, nodes)
         |> push_event("node_added", %{node: serialize_node(node)})}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Failed to add node")}
    end
  end

  @impl true
  def handle_event("select_node", %{"id" => node_id}, socket) do
    node = find_node(socket.assigns.nodes, node_id)

    upstream_vars =
      if node do
        compute_upstream_variables(socket.assigns.nodes, socket.assigns.edges, node_id)
      else
        []
      end

    {:noreply,
     socket
     |> assign(:selected_node, node)
     |> assign(:upstream_variables, upstream_vars)
     |> assign(:show_node_config, node != nil)}
  end

  @impl true
  def handle_event("close_config", _, socket) do
    {:noreply,
     socket
     |> assign(:selected_node, nil)
     |> assign(:show_node_config, false)}
  end

  @impl true
  def handle_event("update_node_config", %{"config" => config}, socket) do
    node = socket.assigns.selected_node

    case Workflows.update_node(node, %{config: config}) do
      {:ok, updated_node} ->
        nodes =
          Enum.map(socket.assigns.nodes, fn n ->
            if n.id == updated_node.id, do: updated_node, else: n
          end)

        {:noreply,
         socket
         |> assign(:nodes, nodes)
         |> assign(:selected_node, updated_node)
         |> put_flash(:info, "Node configuration saved")}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Failed to save configuration")}
    end
  end

  @impl true
  def handle_event("delete_node", %{"id" => node_id}, socket) do
    node = find_node(socket.assigns.nodes, node_id)

    case Workflows.delete_node(node) do
      {:ok, _} ->
        nodes = Enum.reject(socket.assigns.nodes, &(&1.id == node_id))

        edges =
          Enum.reject(
            socket.assigns.edges,
            &(&1.source_node_id == node_id || &1.target_node_id == node_id)
          )

        {:noreply,
         socket
         |> assign(:nodes, nodes)
         |> assign(:edges, edges)
         |> assign(:selected_node, nil)
         |> assign(:show_node_config, false)
         |> push_event("node_deleted", %{id: node_id})}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to delete node")}
    end
  end

  @impl true
  def handle_event("save_workflow", _, socket) do
    case Workflows.increment_version(socket.assigns.workflow) do
      {:ok, workflow} ->
        # Create version snapshot on save
        Workflows.create_version_snapshot(workflow, summary: "Published v#{workflow.version}")

        {:noreply,
         socket
         |> assign(:workflow, workflow)
         |> put_flash(:info, "Workflow saved (v#{workflow.version})")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to save workflow")}
    end
  end

  @impl true
  def handle_event("toggle_version_history", _, socket) do
    {:noreply, assign(socket, :show_version_history, !socket.assigns.show_version_history)}
  end

  @impl true
  def handle_event("toggle_test_panel", _, socket) do
    {:noreply, assign(socket, :show_test_panel, !socket.assigns.show_test_panel)}
  end

  @impl true
  def handle_event("toggle_chat_panel", _, socket) do
    {:noreply, assign(socket, :show_chat_panel, !socket.assigns.show_chat_panel)}
  end

  @impl true
  def handle_event("search_nodes", %{"value" => search}, socket) do
    {:noreply, assign(socket, :node_search, search)}
  end

  @impl true
  def handle_event("clear_node_search", _, socket) do
    {:noreply, assign(socket, :node_search, "")}
  end

  @impl true
  def handle_event("toggle_keyboard_help", _, socket) do
    {:noreply, assign(socket, :show_keyboard_help, !socket.assigns.show_keyboard_help)}
  end

  @impl true
  def handle_event("duplicate_node", %{"id" => node_id}, socket) do
    node = find_node(socket.assigns.nodes, node_id)

    if node do
      attrs = %{
        type: node.type,
        name: node.name <> " (copy)",
        position_x: node.position_x + 50,
        position_y: node.position_y + 50,
        config: node.config
      }

      case Workflows.create_node(socket.assigns.workflow, attrs) do
        {:ok, new_node} ->
          nodes = socket.assigns.nodes ++ [new_node]

          {:noreply,
           socket
           |> assign(:nodes, nodes)
           |> push_event("node_added", %{node: serialize_node(new_node)})}

        {:error, _changeset} ->
          {:noreply, put_flash(socket, :error, "Failed to duplicate node")}
      end
    else
      {:noreply, socket}
    end
  end

  # Agent modal events
  @impl true
  def handle_event("show_agent_modal", _, socket) do
    {:noreply,
     socket
     |> assign(:show_agent_modal, true)
     |> assign(:agent_changeset, Agents.change_agent(%Agent{}))}
  end

  @impl true
  def handle_event("hide_agent_modal", _, socket) do
    {:noreply, assign(socket, :show_agent_modal, false)}
  end

  @impl true
  def handle_event("validate_agent", %{"agent" => agent_params}, socket) do
    changeset =
      %Agent{}
      |> Agents.change_agent(agent_params)
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :agent_changeset, changeset)}
  end

  @impl true
  def handle_event("save_agent", %{"agent" => agent_params}, socket) do
    case Agents.create_agent(socket.assigns.organization, agent_params) do
      {:ok, agent} ->
        agents = socket.assigns.agents ++ [agent]

        {:noreply,
         socket
         |> assign(:agents, agents)
         |> assign(:show_agent_modal, false)
         |> put_flash(:info, "Assistant created successfully")}

      {:error, changeset} ->
        {:noreply, assign(socket, :agent_changeset, changeset)}
    end
  end

  @impl true
  def handle_info({:node_created, node}, socket) do
    nodes = socket.assigns.nodes ++ [node]
    {:noreply, assign(socket, :nodes, nodes)}
  end

  @impl true
  def handle_info({:node_updated, node}, socket) do
    nodes =
      Enum.map(socket.assigns.nodes, fn n ->
        if n.id == node.id, do: node, else: n
      end)

    {:noreply, assign(socket, :nodes, nodes)}
  end

  @impl true
  def handle_info({:node_deleted, node}, socket) do
    nodes = Enum.reject(socket.assigns.nodes, &(&1.id == node.id))
    {:noreply, assign(socket, :nodes, nodes)}
  end

  @impl true
  def handle_info({:delete_node, node_id}, socket) do
    node = find_node(socket.assigns.nodes, node_id)

    if node do
      case Workflows.delete_node(node) do
        {:ok, _} ->
          nodes = Enum.reject(socket.assigns.nodes, &(&1.id == node_id))

          edges =
            Enum.reject(socket.assigns.edges, fn e ->
              e.source_node_id == node_id || e.target_node_id == node_id
            end)

          {:noreply,
           socket
           |> assign(:nodes, nodes)
           |> assign(:edges, edges)
           |> assign(:selected_node, nil)
           |> assign(:show_node_config, false)}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Failed to delete node")}
      end
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_info({:edge_created, edge}, socket) do
    edges = socket.assigns.edges ++ [edge]
    {:noreply, assign(socket, :edges, edges)}
  end

  @impl true
  def handle_info({:update_node_config, config}, socket) do
    node = socket.assigns.selected_node

    case Workflows.update_node(node, %{config: config}) do
      {:ok, updated_node} ->
        nodes =
          Enum.map(socket.assigns.nodes, fn n ->
            if n.id == updated_node.id, do: updated_node, else: n
          end)

        {:noreply,
         socket
         |> assign(:nodes, nodes)
         |> assign(:selected_node, updated_node)}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Failed to save configuration")}
    end
  end

  @impl true
  def handle_info({:variable_selected, field_id, variable_text}, socket) do
    # Append variable to the field's current value in selected node config
    node = socket.assigns.selected_node

    if node do
      current_config = node.config || %{}
      current_value = Map.get(current_config, to_string(field_id), "")
      new_value = current_value <> variable_text
      new_config = Map.put(current_config, to_string(field_id), new_value)

      case Workflows.update_node(node, %{config: new_config}) do
        {:ok, updated_node} ->
          nodes =
            Enum.map(socket.assigns.nodes, fn n ->
              if n.id == updated_node.id, do: updated_node, else: n
            end)

          {:noreply,
           socket
           |> assign(:nodes, nodes)
           |> assign(:selected_node, updated_node)}

        {:error, _changeset} ->
          {:noreply, put_flash(socket, :error, "Failed to insert variable")}
      end
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_info({:workflow_restored, workflow}, socket) do
    # Reload the workflow data after restore
    {:noreply,
     socket
     |> assign(:workflow, workflow)
     |> assign(:nodes, workflow.nodes)
     |> assign(:edges, workflow.edges)
     |> assign(:show_version_history, false)
     |> push_event("reload_canvas", %{
       nodes: Enum.map(workflow.nodes, &serialize_node/1),
       edges: Enum.map(workflow.edges, &serialize_edge/1)
     })}
  end

  @impl true
  def handle_info(:close_chat_panel, socket) do
    {:noreply, assign(socket, :show_chat_panel, false)}
  end

  @impl true
  def handle_info({:chat_message, component_id, message, session}, socket) do
    # Extract assigns before start_async to avoid copying entire socket
    org = socket.assigns.organization
    workflow_id = socket.assigns.workflow.id

    socket =
      start_async(socket, {:chat_response, component_id}, fn ->
        generate_chat_response(org, session, message, workflow_id)
      end)

    {:noreply, socket}
  end

  @impl true
  def handle_info({:run_workflow_test, input_json, dry_run}, socket) do
    socket = push_event(socket, "execution_start", %{})

    case Jason.decode(input_json) do
      {:ok, input_data} ->
        workflow = Workflows.get_workflow_with_graph!(socket.assigns.workflow.id)
        context = %{input: input_data, dry_run: dry_run, trace: true}

        case Executor.execute(workflow, context) do
          {:ok, results} ->
            send_update(AgenticWeb.WorkflowLive.TestPanelComponent,
              id: "test-panel",
              workflow: socket.assigns.workflow,
              results: results
            )

            node_states = build_node_states_from_trace(results[:trace] || [])
            {:noreply, push_event(socket, "execution_complete", %{node_states: node_states})}

          {:error, reason} ->
            send_update(AgenticWeb.WorkflowLive.TestPanelComponent,
              id: "test-panel",
              workflow: socket.assigns.workflow,
              error: inspect(reason)
            )

            {:noreply, push_event(socket, "execution_error", %{})}
        end

      {:error, _} ->
        send_update(AgenticWeb.WorkflowLive.TestPanelComponent,
          id: "test-panel",
          workflow: socket.assigns.workflow,
          error: "Invalid JSON input"
        )

        {:noreply, socket}
    end
  end

  # Async handlers for chat panel AI responses

  @impl true
  def handle_async({:chat_response, component_id}, {:ok, {:ok, response}}, socket) do
    # Update the chat panel component with the response
    send_update(AgenticWeb.WorkflowLive.ChatPanelComponent,
      id: component_id,
      response: response
    )

    # Reload workflow to show any changes made by the agent
    workflow = Workflows.get_workflow_with_graph!(socket.assigns.workflow.id)

    {:noreply,
     socket
     |> assign(:workflow, workflow)
     |> assign(:nodes, workflow.nodes)
     |> assign(:edges, workflow.edges)
     |> push_event("graph_updated", %{
       nodes: Enum.map(workflow.nodes, &serialize_node/1),
       edges: Enum.map(workflow.edges, &serialize_edge/1)
     })}
  end

  @impl true
  def handle_async({:chat_response, component_id}, {:ok, {:error, reason}}, socket) do
    send_update(AgenticWeb.WorkflowLive.ChatPanelComponent,
      id: component_id,
      response: "I encountered an error: #{inspect(reason)}"
    )

    {:noreply, socket}
  end

  @impl true
  def handle_async({:chat_response, _component_id}, {:exit, _reason}, socket) do
    {:noreply, put_flash(socket, :error, "AI response failed")}
  end

  defp build_node_states_from_trace(trace) do
    Enum.map(trace, fn {node_id, _node_name, status, _output} ->
      state =
        case status do
          :ok -> "success"
          :error -> "error"
          _ -> "unknown"
        end

      %{id: node_id, state: state}
    end)
  end

  # Generate AI response for workflow modification requests
  defp generate_chat_response(org, session, _message, workflow_id) do
    # Build messages from conversation history for context
    conversation = Conversations.get_conversation_with_messages!(session.conversation_id)

    messages =
      conversation.messages
      |> Enum.map(fn m -> %{role: m.role, content: m.content} end)

    # Run the NL Builder agent with workflow context
    case NLBuilderAgent.run(org, messages, workflow_id: workflow_id) do
      {:ok, response, _workflow_id} ->
        {:ok, response}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp find_node(nodes, id) do
    Enum.find(nodes, &(&1.id == id))
  end

  defp filter_node_types(node_types_by_category, ""), do: node_types_by_category

  defp filter_node_types(node_types_by_category, search) do
    search_lower = String.downcase(search)

    node_types_by_category
    |> Enum.map(fn {category, category_meta, types} ->
      filtered_types =
        Enum.filter(types, fn {_type, config} ->
          label_match = String.contains?(String.downcase(config.label || ""), search_lower)
          desc_match = String.contains?(String.downcase(config.description || ""), search_lower)
          label_match || desc_match
        end)

      {category, category_meta, filtered_types}
    end)
    |> Enum.filter(fn {_category, _meta, types} -> types != [] end)
  end

  # Computes variables available from nodes upstream of the given node.
  # Traverses the DAG backwards from the node to find all reachable nodes.
  defp compute_upstream_variables(nodes, edges, node_id) do
    upstream_nodes = get_upstream_nodes(nodes, edges, node_id)

    Enum.flat_map(upstream_nodes, fn node ->
      node_def = NodeTypes.get(node.type)
      outputs = (node_def && node_def[:outputs]) || []

      Enum.map(outputs, fn output ->
        %{
          path: "#{node.name}.#{output}",
          node_name: node.name,
          node_type: node.type,
          output_name: output,
          description: "Output from #{node.name}"
        }
      end)
    end)
    |> Enum.sort_by(& &1.path)
  end

  # Gets all nodes that can reach the given node (upstream in the DAG).
  # Uses BFS traversal backwards through edges.
  defp get_upstream_nodes(nodes, edges, target_node_id) do
    # Build reverse adjacency map: node_id -> list of source node IDs
    reverse_edges =
      edges
      |> Enum.group_by(& &1.target_node_id)
      |> Enum.map(fn {target, edge_list} ->
        {target, Enum.map(edge_list, & &1.source_node_id)}
      end)
      |> Map.new()

    # BFS backwards from target
    visited = bfs_upstream(reverse_edges, [target_node_id], MapSet.new([target_node_id]))

    # Return node structs for visited IDs (excluding the target itself)
    visited
    |> MapSet.delete(target_node_id)
    |> Enum.map(fn id -> Enum.find(nodes, &(&1.id == id)) end)
    |> Enum.filter(& &1)
  end

  defp bfs_upstream(_reverse_edges, [], visited), do: visited

  defp bfs_upstream(reverse_edges, [current | rest], visited) do
    sources = Map.get(reverse_edges, current, [])
    new_sources = Enum.reject(sources, &MapSet.member?(visited, &1))
    new_visited = Enum.reduce(new_sources, visited, &MapSet.put(&2, &1))
    bfs_upstream(reverse_edges, rest ++ new_sources, new_visited)
  end

  defp serialize_node(node) do
    node_def = NodeTypes.get(node.type)
    category = node_def && node_def.category
    category_meta = category && NodeTypes.categories()[category]

    %{
      id: node.id,
      type: node.type,
      data: %{
        label: node.name,
        description: node_def && node_def.description,
        config: node.config,
        category: category,
        category_color: category_meta && category_meta.color,
        category_icon: category_meta && category_meta.icon,
        inputs: node_def && node_def.inputs,
        outputs: node_def && node_def.outputs
      },
      position: %{x: node.position_x, y: node.position_y}
    }
  end

  defp serialize_edge(edge) do
    %{
      id: edge.id,
      source: edge.source_node_id,
      target: edge.target_node_id,
      sourceHandle: edge.source_handle,
      targetHandle: edge.target_handle,
      label: edge.label
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="h-screen flex flex-col">
      <div class="navbar bg-base-200 px-4">
        <div class="flex-1">
          <.link navigate={~p"/workflows"} class="btn btn-ghost btn-sm">
            <.icon name="hero-arrow-left" class="w-4 h-4" /> Back
          </.link>
          <span class="text-lg font-semibold ml-4">{@workflow.name}</span>
          <span class="badge badge-ghost ml-2">v{@workflow.version}</span>
        </div>
        <div class="flex-none gap-2">
          <button
            phx-click="toggle_chat_panel"
            class={"btn btn-sm #{if @show_chat_panel, do: "btn-secondary", else: "btn-ghost"}"}
          >
            <.icon name="hero-chat-bubble-left-right" class="w-4 h-4" /> AI Chat
          </button>
          <button
            phx-click="toggle_test_panel"
            class={"btn btn-sm #{if @show_test_panel, do: "btn-secondary", else: "btn-ghost"}"}
          >
            <.icon name="hero-beaker" class="w-4 h-4" /> Test
          </button>
          <button
            phx-click="toggle_version_history"
            class={"btn btn-sm #{if @show_version_history, do: "btn-secondary", else: "btn-ghost"}"}
          >
            <.icon name="hero-clock" class="w-4 h-4" /> History
          </button>
          <button phx-click="save_workflow" class="btn btn-primary btn-sm">
            <.icon name="hero-cloud-arrow-up" class="w-4 h-4" /> Save
          </button>
        </div>
      </div>

      <div class="flex-1 flex overflow-hidden">
        <div class="w-72 bg-base-200 overflow-y-auto border-r border-base-300">
          <div class="p-4 border-b border-base-300">
            <h3 class="font-semibold">Add Nodes</h3>
            <p class="text-xs text-base-content/60 mb-2">Drag nodes onto the canvas</p>
            <div class="relative">
              <input
                type="text"
                placeholder="Search nodes..."
                value={@node_search}
                phx-keyup="search_nodes"
                phx-debounce="150"
                class="input input-sm input-bordered w-full pr-8"
              />
              <%= if @node_search != "" do %>
                <button
                  type="button"
                  phx-click="clear_node_search"
                  class="absolute right-2 top-1/2 -translate-y-1/2 text-base-content/40 hover:text-base-content/70"
                >
                  <.icon name="hero-x-mark" class="w-4 h-4" />
                </button>
              <% end %>
            </div>
          </div>
          <%= for {_category, category_meta, types} <- filter_node_types(@node_types_by_category, @node_search) do %>
            <div class="border-b border-base-300">
              <div class={"px-4 py-2 bg-#{category_meta.color}-500/10"}>
                <div class="flex items-center gap-2">
                  <.icon name={category_meta.icon} class={"w-4 h-4 text-#{category_meta.color}-600"} />
                  <span class={"text-sm font-medium text-#{category_meta.color}-700"}>
                    {category_meta.label}
                  </span>
                </div>
                <p class="text-xs text-base-content/60 mt-0.5">{category_meta.description}</p>
              </div>
              <div class="p-2 space-y-1">
                <%= for {type, config} <- types do %>
                  <div
                    class={"group p-2 bg-base-100 rounded cursor-move hover:bg-#{category_meta.color}-50 hover:border-#{category_meta.color}-200 border border-transparent transition-colors"}
                    draggable="true"
                    phx-hook="DraggableNode"
                    id={"node-palette-#{type}"}
                    data-node-type={type}
                    data-node-label={config.label}
                  >
                    <div class="text-sm font-medium">{config.label}</div>
                    <div class="text-xs text-base-content/50 line-clamp-2">{config.description}</div>
                  </div>
                <% end %>
              </div>
            </div>
          <% end %>
          <%= if @node_search != "" && filter_node_types(@node_types_by_category, @node_search) == [] do %>
            <div class="p-4 text-center text-base-content/50 text-sm">
              No nodes match "{@node_search}"
            </div>
          <% end %>
        </div>

        <div class="flex-1 relative overflow-hidden">
          <div
            id="flow-canvas"
            phx-hook="FlowCanvas"
            phx-update="ignore"
            class="absolute inset-0"
            data-nodes={Jason.encode!(Enum.map(@nodes, &serialize_node/1))}
            data-edges={Jason.encode!(Enum.map(@edges, &serialize_edge/1))}
          >
          </div>
        </div>

        <%= if @show_node_config && @selected_node && !@show_version_history do %>
          <div class="w-80 bg-base-200 overflow-y-auto p-4 border-l border-base-300">
            <div class="flex justify-between items-center mb-4">
              <h3 class="font-semibold">Node Configuration</h3>
              <button phx-click="close_config" class="btn btn-ghost btn-sm btn-circle">
                <.icon name="hero-x-mark" class="w-4 h-4" />
              </button>
            </div>

            <.live_component
              module={AgenticWeb.WorkflowLive.NodeConfigComponent}
              id={"node-config-#{@selected_node.id}"}
              node={@selected_node}
              agents={@agents}
              upstream_variables={@upstream_variables}
            />
          </div>
        <% end %>

        <%= if @show_version_history do %>
          <div class="w-80 border-l border-base-300">
            <.live_component
              module={AgenticWeb.WorkflowLive.VersionHistoryComponent}
              id="version-history"
              workflow={@workflow}
            />
          </div>
        <% end %>

        <%= if @show_test_panel do %>
          <div class="w-80 border-l border-base-300">
            <.live_component
              module={AgenticWeb.WorkflowLive.TestPanelComponent}
              id="test-panel"
              workflow={@workflow}
            />
          </div>
        <% end %>
      </div>
      
    <!-- Agent Creation Modal -->
      <%= if @show_agent_modal do %>
        <div class="modal modal-open">
          <div class="modal-box max-w-lg">
            <div class="flex justify-between items-center mb-4">
              <h3 class="font-bold text-lg">Create New Assistant</h3>
              <button phx-click="hide_agent_modal" class="btn btn-ghost btn-sm btn-circle">
                <.icon name="hero-x-mark" class="w-4 h-4" />
              </button>
            </div>

            <.simple_form
              for={to_form(@agent_changeset)}
              id="inline-agent-form"
              phx-change="validate_agent"
              phx-submit="save_agent"
            >
              <.input
                field={to_form(@agent_changeset)[:name]}
                type="text"
                label="Name"
                placeholder="My Assistant"
              />
              <.input
                field={to_form(@agent_changeset)[:description]}
                type="textarea"
                label="Description"
              />
              <.input
                field={to_form(@agent_changeset)[:model_provider]}
                type="select"
                label="Model Provider"
                options={[{"OpenAI Compatible", "openai_compatible"}, {"Anthropic", "anthropic"}]}
              />
              <.input
                field={to_form(@agent_changeset)[:model_name]}
                type="text"
                label="Model Name"
                placeholder="gpt-4o"
              />
              <.input
                field={to_form(@agent_changeset)[:system_prompt]}
                type="textarea"
                label="System Prompt"
                placeholder="You are a helpful assistant..."
              />
              <:actions>
                <.button type="button" phx-click="hide_agent_modal" class="btn-ghost">Cancel</.button>
                <.button phx-disable-with="Creating...">Create Assistant</.button>
              </:actions>
            </.simple_form>
          </div>
          <div class="modal-backdrop" phx-click="hide_agent_modal"></div>
        </div>
      <% end %>

      <%= if @show_keyboard_help do %>
        <div class="modal modal-open">
          <div class="modal-box max-w-md">
            <div class="flex justify-between items-center mb-4">
              <h3 class="font-bold text-lg">Keyboard Shortcuts</h3>
              <button phx-click="toggle_keyboard_help" class="btn btn-ghost btn-sm btn-circle">
                <.icon name="hero-x-mark" class="w-4 h-4" />
              </button>
            </div>

            <div class="space-y-3">
              <div class="text-sm font-semibold text-base-content/70 uppercase tracking-wide">
                Canvas
              </div>
              <div class="grid grid-cols-2 gap-2 text-sm">
                <div class="flex items-center gap-2">
                  <kbd class="kbd kbd-sm">Scroll</kbd>
                  <span class="text-base-content/70">Zoom in/out</span>
                </div>
                <div class="flex items-center gap-2">
                  <kbd class="kbd kbd-sm">Drag</kbd>
                  <span class="text-base-content/70">Pan canvas</span>
                </div>
              </div>

              <div class="divider my-2"></div>

              <div class="text-sm font-semibold text-base-content/70 uppercase tracking-wide">
                Nodes
              </div>
              <div class="grid grid-cols-2 gap-2 text-sm">
                <div class="flex items-center gap-2">
                  <kbd class="kbd kbd-sm">Click</kbd>
                  <span class="text-base-content/70">Select node</span>
                </div>
                <div class="flex items-center gap-2">
                  <kbd class="kbd kbd-sm">⇧ Click</kbd>
                  <span class="text-base-content/70">Multi-select</span>
                </div>
                <div class="flex items-center gap-2">
                  <kbd class="kbd kbd-sm">Delete</kbd>
                  <span class="text-base-content/70">Delete selected</span>
                </div>
                <div class="flex items-center gap-2">
                  <kbd class="kbd kbd-sm">⌘D</kbd>
                  <span class="text-base-content/70">Duplicate node</span>
                </div>
                <div class="flex items-center gap-2">
                  <kbd class="kbd kbd-sm">Esc</kbd>
                  <span class="text-base-content/70">Close config</span>
                </div>
              </div>

              <div class="divider my-2"></div>

              <div class="text-sm font-semibold text-base-content/70 uppercase tracking-wide">
                Workflow
              </div>
              <div class="grid grid-cols-2 gap-2 text-sm">
                <div class="flex items-center gap-2">
                  <kbd class="kbd kbd-sm">⌘S</kbd>
                  <span class="text-base-content/70">Save workflow</span>
                </div>
                <div class="flex items-center gap-2">
                  <kbd class="kbd kbd-sm">?</kbd>
                  <span class="text-base-content/70">Show help</span>
                </div>
              </div>
            </div>
          </div>
          <div class="modal-backdrop" phx-click="toggle_keyboard_help"></div>
        </div>
      <% end %>

      <%= if @show_chat_panel do %>
        <.live_component
          module={AgenticWeb.WorkflowLive.ChatPanelComponent}
          id="chat-panel"
          workflow={@workflow}
          organization={@organization}
          user={@current_user}
        />
      <% end %>
    </div>
    """
  end
end
