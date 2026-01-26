defmodule Agentic.Workflows do
  @moduledoc """
  The Workflows context manages workflow definitions including
  workflows, nodes, edges, and triggers.
  """

  # SEC-01 Audit Notes:
  # - list_workflows/1 - SAFE: requires Organization, scopes by org_id
  # - get_workflow!/1 - CAUTION: ID-only lookup, use get_workflow!/2 when org available
  # - get_workflow!/2 - SAFE: org-scoped version
  # - get_workflow_with_graph!/1 - CAUTION: ID-only, use get_workflow_with_graph!/2 when org available
  # - get_workflow_with_graph!/2 - SAFE: org-scoped version
  # - Nodes/Edges: scoped via workflow_id FK, parent query determines access
  # - Triggers: get_trigger_by_webhook_token is intentionally global (webhook routing)

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.Workflows.{Workflow, Node, Edge, Trigger, WorkflowVersion, TestCase}
  alias Agentic.Accounts.Organization

  ## Workflows

  @doc """
  Lists all workflows for an organization.
  """
  def list_workflows(%Organization{} = org) do
    Workflow
    |> where([w], w.organization_id == ^org.id)
    |> order_by([w], desc: w.updated_at)
    |> Repo.all()
  end

  @doc """
  Gets a single workflow.

  Raises `Ecto.NoResultsError` if the Workflow does not exist.
  """
  def get_workflow!(id), do: Repo.get!(Workflow, id)

  @doc """
  Gets a single workflow, scoped to an organization.
  Raises `Ecto.NoResultsError` if the Workflow does not exist or belongs to a different org.

  Use this version when you have org context and need to verify ownership.
  """
  def get_workflow!(%Organization{} = org, id) do
    Workflow
    |> where([w], w.id == ^id and w.organization_id == ^org.id)
    |> Repo.one!()
  end

  @doc """
  Gets a workflow with all associations preloaded.
  """
  def get_workflow_with_graph!(id) do
    Workflow
    |> preload([:nodes, :edges, :triggers])
    |> Repo.get!(id)
  end

  @doc """
  Gets a workflow with all associations preloaded, scoped to an organization.
  """
  def get_workflow_with_graph!(%Organization{} = org, id) do
    Workflow
    |> where([w], w.id == ^id and w.organization_id == ^org.id)
    |> preload([:nodes, :edges, :triggers])
    |> Repo.one!()
  end

  @doc """
  Creates a workflow.
  """
  def create_workflow(%Organization{} = org, attrs) do
    %Workflow{organization_id: org.id}
    |> Workflow.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a workflow.
  """
  def update_workflow(%Workflow{} = workflow, attrs) do
    workflow
    |> Workflow.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a workflow.
  """
  def delete_workflow(%Workflow{} = workflow) do
    Repo.delete(workflow)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking workflow changes.
  """
  def change_workflow(%Workflow{} = workflow, attrs \\ %{}) do
    Workflow.changeset(workflow, attrs)
  end

  @doc """
  Activates a workflow (changes status to active).
  """
  def activate_workflow(%Workflow{} = workflow) do
    update_workflow(workflow, %{status: "active"})
  end

  @doc """
  Pauses a workflow.
  """
  def pause_workflow(%Workflow{} = workflow) do
    update_workflow(workflow, %{status: "paused"})
  end

  @doc """
  Increments the workflow version.
  """
  def increment_version(%Workflow{} = workflow) do
    update_workflow(workflow, %{version: workflow.version + 1})
  end

  @doc """
  Clones a workflow from a template or existing workflow.
  Generates new UUIDs for workflow, nodes, and edges.
  Maintains edge references by remapping node IDs.

  ## Parameters
    - org: The organization to create the workflow in
    - template_or_workflow: Either a template map (from WorkflowTemplates) or a Workflow struct
    - attrs: Optional attributes to override (e.g., name)

  ## Examples

      iex> template = WorkflowTemplates.get("lead_capture_email")
      iex> clone_workflow(org, template)
      {:ok, %Workflow{}}

      iex> clone_workflow(org, existing_workflow, %{name: "Copy of My Workflow"})
      {:ok, %Workflow{}}
  """
  def clone_workflow(%Organization{} = org, template_or_workflow, attrs \\ %{}) do
    Repo.transact(fn ->
      # Handle both template maps and Workflow structs
      {workflow_attrs, source_nodes, source_edges} =
        case template_or_workflow do
          %Workflow{} = workflow ->
            workflow = Repo.preload(workflow, [:nodes, :edges])

            {
              %{name: "Copy of #{workflow.name}", description: workflow.description},
              workflow.nodes,
              workflow.edges
            }

          %{nodes: nodes, edges: edges} = template ->
            {
              %{name: template.name, description: template.description},
              nodes,
              edges
            }
        end

      # Create new workflow with merged attributes
      merged_attrs =
        workflow_attrs
        |> Map.merge(Map.new(attrs, fn {k, v} -> {to_string(k), v} end))

      {:ok, new_workflow} = create_workflow(org, merged_attrs)

      # Build node ID mapping (old_id -> new_id)
      node_id_map =
        source_nodes
        |> Enum.map(fn node ->
          old_id =
            if is_map(node) do
              node[:id] || node["id"]
            else
              node.id
            end

          {old_id, Ecto.UUID.generate()}
        end)
        |> Map.new()

      # Clone nodes with new IDs
      for node <- source_nodes do
        old_id =
          if is_map(node) do
            node[:id] || node["id"]
          else
            node.id
          end

        new_id = Map.get(node_id_map, old_id)

        node_attrs =
          if is_struct(node) do
            Map.take(node, [:type, :name, :position_x, :position_y, :config])
          else
            %{
              type: node[:type] || node["type"],
              name: node[:name] || node["name"],
              position_x: node[:position_x] || node["position_x"] || 0,
              position_y: node[:position_y] || node["position_y"] || 0,
              config: node[:config] || node["config"] || %{}
            }
          end

        %Node{id: new_id, workflow_id: new_workflow.id}
        |> Node.changeset(node_attrs)
        |> Repo.insert!()
      end

      # Clone edges with remapped node IDs
      for edge <- source_edges do
        old_source =
          if is_map(edge) do
            edge[:source_node_id] || edge["source_node_id"]
          else
            edge.source_node_id
          end

        old_target =
          if is_map(edge) do
            edge[:target_node_id] || edge["target_node_id"]
          else
            edge.target_node_id
          end

        edge_attrs = %{
          source_node_id: Map.get(node_id_map, old_source),
          target_node_id: Map.get(node_id_map, old_target),
          source_handle:
            if(is_map(edge),
              do: edge[:source_handle] || edge["source_handle"],
              else: edge.source_handle
            ),
          target_handle:
            if(is_map(edge),
              do: edge[:target_handle] || edge["target_handle"],
              else: edge.target_handle
            ),
          label:
            if(is_map(edge),
              do: edge[:label] || edge["label"],
              else: edge.label
            )
        }

        %Edge{workflow_id: new_workflow.id}
        |> Edge.changeset(edge_attrs)
        |> Repo.insert!()
      end

      {:ok, get_workflow_with_graph!(new_workflow.id)}
    end)
  end

  ## Nodes

  @doc """
  Lists all nodes for a workflow.
  """
  def list_nodes(%Workflow{} = workflow) do
    Node
    |> where([n], n.workflow_id == ^workflow.id)
    |> Repo.all()
  end

  @doc """
  Gets a single node.
  """
  def get_node!(id), do: Repo.get!(Node, id)

  @doc """
  Creates a node.
  """
  def create_node(%Workflow{} = workflow, attrs) do
    %Node{workflow_id: workflow.id}
    |> Node.changeset(attrs)
    |> Repo.insert()
    |> broadcast_change(workflow, :node_created)
  end

  @doc """
  Updates a node.
  """
  def update_node(%Node{} = node, attrs) do
    node
    |> Node.changeset(attrs)
    |> Repo.update()
    |> broadcast_change_for_node(node, :node_updated)
  end

  @doc """
  Updates node position (for drag and drop).
  """
  def update_node_position(%Node{} = node, x, y) do
    update_node(node, %{position_x: x, position_y: y})
  end

  @doc """
  Deletes a node and its connected edges.
  """
  def delete_node(%Node{} = node) do
    Repo.transact(fn ->
      # Delete connected edges first
      Edge
      |> where([e], e.source_node_id == ^node.id or e.target_node_id == ^node.id)
      |> Repo.delete_all()

      Repo.delete(node)
    end)
    |> broadcast_change_for_node(node, :node_deleted)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking node changes.
  """
  def change_node(%Node{} = node, attrs \\ %{}) do
    Node.changeset(node, attrs)
  end

  ## Edges

  @doc """
  Lists all edges for a workflow.
  """
  def list_edges(%Workflow{} = workflow) do
    Edge
    |> where([e], e.workflow_id == ^workflow.id)
    |> Repo.all()
  end

  @doc """
  Gets a single edge.
  """
  def get_edge!(id), do: Repo.get!(Edge, id)

  @doc """
  Creates an edge between two nodes.
  """
  def create_edge(%Workflow{} = workflow, attrs) do
    %Edge{workflow_id: workflow.id}
    |> Edge.changeset(attrs)
    |> Repo.insert()
    |> broadcast_change(workflow, :edge_created)
  end

  @doc """
  Updates an edge.
  """
  def update_edge(%Edge{} = edge, attrs) do
    edge
    |> Edge.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes an edge.
  """
  def delete_edge(%Edge{} = edge) do
    Repo.delete(edge)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking edge changes.
  """
  def change_edge(%Edge{} = edge, attrs \\ %{}) do
    Edge.changeset(edge, attrs)
  end

  ## Triggers

  @doc """
  Lists all triggers for a workflow.
  """
  def list_triggers(%Workflow{} = workflow) do
    Trigger
    |> where([t], t.workflow_id == ^workflow.id)
    |> Repo.all()
  end

  @doc """
  Gets a single trigger.
  """
  def get_trigger!(id), do: Repo.get!(Trigger, id)

  @doc """
  Gets a trigger by webhook token.
  """
  def get_trigger_by_webhook_token(token) do
    Repo.get_by(Trigger, webhook_token: token)
  end

  @doc """
  Lists all enabled triggers of a given type.
  Used by webhook handlers to find workflows to trigger.
  """
  def list_triggers_by_type(type) do
    Trigger
    |> where([t], t.type == ^type and t.enabled == true)
    |> Repo.all()
    |> Repo.preload(:workflow)
  end

  @doc """
  Lists all enabled webhook triggers that reference an integration by ID.
  Used by HTTP webhook handling to find workflows to trigger.
  """
  def list_triggers_by_integration(integration_id) do
    Trigger
    |> where([t], t.type == "webhook" and t.enabled == true)
    |> where([t], fragment("?->>'integration_id' = ?", t.config, ^integration_id))
    |> Repo.all()
  end

  @doc """
  Finds a workflow trigger by its configured email address.
  Email triggers store their inbound address in config["email_address"].
  Also supports pattern matching: workflow-{id}@domain format.

  Returns nil if no matching trigger found.
  """
  def get_trigger_by_email_address(email_address) when is_binary(email_address) do
    # Try exact match first
    exact_match =
      Trigger
      |> where([t], t.type == "email" and t.enabled == true)
      |> where([t], fragment("?->>'email_address' = ?", t.config, ^email_address))
      |> Repo.one()

    if exact_match do
      exact_match
    else
      # Try pattern extraction: workflow-{id}@...
      case Regex.run(~r/^workflow-([a-f0-9-]+)@/i, email_address) do
        [_, trigger_id] ->
          Repo.get(Trigger, trigger_id)

        _ ->
          # Try matching with wildcard domain
          # If address is foo@inbound.example.com, check for foo@*
          local_part = email_address |> String.split("@") |> List.first()

          Trigger
          |> where([t], t.type == "email" and t.enabled == true)
          |> where([t], fragment("?->>'email_address' LIKE ?", t.config, ^"#{local_part}@%"))
          |> limit(1)
          |> Repo.one()
      end
    end
  end

  @doc """
  Creates a trigger.
  """
  def create_trigger(%Workflow{} = workflow, attrs) do
    %Trigger{workflow_id: workflow.id}
    |> Trigger.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a trigger.
  """
  def update_trigger(%Trigger{} = trigger, attrs) do
    trigger
    |> Trigger.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Enables a trigger.
  """
  def enable_trigger(%Trigger{} = trigger) do
    update_trigger(trigger, %{enabled: true})
  end

  @doc """
  Disables a trigger.
  """
  def disable_trigger(%Trigger{} = trigger) do
    update_trigger(trigger, %{enabled: false})
  end

  @doc """
  Deletes a trigger.
  """
  def delete_trigger(%Trigger{} = trigger) do
    Repo.delete(trigger)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking trigger changes.
  """
  def change_trigger(%Trigger{} = trigger, attrs \\ %{}) do
    Trigger.changeset(trigger, attrs)
  end

  ## Workflow Graph Operations

  @doc """
  Saves the entire workflow graph (nodes and edges) in a single transaction.
  Useful for bulk updates from the flow builder UI.
  """
  def save_workflow_graph(%Workflow{} = workflow, nodes_data, edges_data) do
    Repo.transact(fn ->
      # Upsert nodes
      node_id_map =
        Enum.reduce(nodes_data, %{}, fn node_data, acc ->
          temp_id = node_data["id"] || node_data[:id]

          result =
            case get_existing_node(workflow, temp_id) do
              nil -> create_node(workflow, node_data)
              existing -> update_node(existing, node_data)
            end

          case result do
            {:ok, node} -> Map.put(acc, temp_id, node.id)
            {:error, _} = error -> throw(error)
          end
        end)

      # Create edges with mapped node IDs
      Enum.each(edges_data, fn edge_data ->
        source_id = Map.get(node_id_map, edge_data["source"] || edge_data[:source_node_id])
        target_id = Map.get(node_id_map, edge_data["target"] || edge_data[:target_node_id])

        edge_attrs =
          Map.merge(edge_data, %{
            "source_node_id" => source_id,
            "target_node_id" => target_id
          })

        case create_edge(workflow, edge_attrs) do
          {:ok, _edge} -> :ok
          {:error, _} = error -> throw(error)
        end
      end)

      {:ok, get_workflow_with_graph!(workflow.id)}
    end)
  catch
    {:error, _} = error -> error
  end

  defp get_existing_node(workflow, id) do
    Node
    |> where([n], n.workflow_id == ^workflow.id and n.id == ^id)
    |> Repo.one()
  rescue
    Ecto.Query.CastError -> nil
  end

  @doc """
  Validates workflow graph structure.
  Returns {:ok, workflow} or {:error, errors}.
  """
  def validate_workflow_graph(%Workflow{} = workflow) do
    workflow = Repo.preload(workflow, [:nodes, :edges, :triggers])
    errors = []

    # Check for at least one trigger node
    trigger_nodes =
      Enum.filter(workflow.nodes, fn node ->
        String.starts_with?(node.type, "trigger_")
      end)

    errors =
      if Enum.empty?(trigger_nodes) do
        ["Workflow must have at least one trigger node" | errors]
      else
        errors
      end

    # Check for disconnected nodes
    connected_node_ids =
      workflow.edges
      |> Enum.flat_map(fn edge -> [edge.source_node_id, edge.target_node_id] end)
      |> MapSet.new()

    all_node_ids = workflow.nodes |> Enum.map(& &1.id) |> MapSet.new()

    disconnected =
      MapSet.difference(all_node_ids, connected_node_ids)
      |> MapSet.to_list()
      # Trigger nodes can be disconnected (they are entry points)
      |> Enum.reject(fn id ->
        node = Enum.find(workflow.nodes, &(&1.id == id))
        node && String.starts_with?(node.type, "trigger_")
      end)

    errors =
      if Enum.empty?(disconnected) do
        errors
      else
        ["Workflow has disconnected nodes" | errors]
      end

    if Enum.empty?(errors) do
      {:ok, workflow}
    else
      {:error, errors}
    end
  end

  ## Workflow Versions

  @doc """
  Lists all versions for a workflow, ordered by version number descending.
  Limited to 50 most recent versions.
  """
  def list_versions(%Workflow{} = workflow) do
    WorkflowVersion
    |> where([v], v.workflow_id == ^workflow.id)
    |> order_by([v], desc: v.version_number)
    |> limit(50)
    |> Repo.all()
  end

  @doc """
  Gets a single workflow version by ID.
  Raises `Ecto.NoResultsError` if not found.
  """
  def get_version!(id), do: Repo.get!(WorkflowVersion, id)

  @doc """
  Creates a version snapshot of a workflow.

  Preloads the workflow with nodes and edges, builds a snapshot map,
  and auto-assigns the next version number.

  ## Options
    - `:summary` - Optional change summary string

  ## Examples

      iex> create_version_snapshot(workflow, summary: "Added email node")
      {:ok, %WorkflowVersion{}}
  """
  def create_version_snapshot(%Workflow{} = workflow, opts \\ []) do
    workflow = Repo.preload(workflow, [:nodes, :edges])
    snapshot = build_snapshot(workflow)

    # Get next version number
    max_version =
      WorkflowVersion
      |> where([v], v.workflow_id == ^workflow.id)
      |> select([v], max(v.version_number))
      |> Repo.one() || 0

    next_version = max_version + 1

    %WorkflowVersion{workflow_id: workflow.id}
    |> WorkflowVersion.changeset(%{
      version_number: next_version,
      snapshot: snapshot,
      change_summary: opts[:summary]
    })
    |> Repo.insert()
  end

  @doc """
  Deletes old versions beyond the keep limit for a workflow.

  ## Options
    - `:keep` - Number of versions to keep (default: 50)
  """
  def delete_old_versions(workflow_id, opts \\ []) do
    keep = Keyword.get(opts, :keep, 50)

    # Get IDs of versions to keep (most recent)
    keep_ids =
      WorkflowVersion
      |> where([v], v.workflow_id == ^workflow_id)
      |> order_by([v], desc: v.version_number)
      |> limit(^keep)
      |> select([v], v.id)
      |> Repo.all()

    # Delete versions not in keep list
    WorkflowVersion
    |> where([v], v.workflow_id == ^workflow_id)
    |> where([v], v.id not in ^keep_ids)
    |> Repo.delete_all()
  end

  @doc """
  Compares two workflow versions and returns the diff.
  Uses JsonDiffEx for structural comparison.
  """
  def compare_versions(version_a_id, version_b_id) do
    version_a = get_version!(version_a_id)
    version_b = get_version!(version_b_id)

    diff = JsonDiffEx.diff(version_a.snapshot, version_b.snapshot)

    %{
      version_a: version_a,
      version_b: version_b,
      diff: diff
    }
  end

  @doc """
  Computes diff between current workflow state and a version snapshot.
  """
  def diff_from_current(%Workflow{} = workflow, version_id) do
    workflow = Repo.preload(workflow, [:nodes, :edges])
    version = get_version!(version_id)

    current_snapshot = build_snapshot(workflow)
    diff = JsonDiffEx.diff(version.snapshot, current_snapshot)

    %{
      version: version,
      current: current_snapshot,
      diff: diff
    }
  end

  @doc """
  Restores a workflow to a previous version.
  This creates a NEW version (does not modify history).
  Returns the updated workflow.
  """
  def restore_version(%Workflow{} = workflow, version_id) do
    version = get_version!(version_id)
    workflow = Repo.preload(workflow, [:nodes, :edges])

    Repo.transact(fn ->
      # Delete existing nodes and edges
      from(n in Node, where: n.workflow_id == ^workflow.id) |> Repo.delete_all()
      from(e in Edge, where: e.workflow_id == ^workflow.id) |> Repo.delete_all()

      # Build node ID mapping (snapshot IDs may be strings)
      node_id_map =
        (version.snapshot["nodes"] || [])
        |> Enum.map(fn node ->
          old_id = node["id"]
          {old_id, Ecto.UUID.generate()}
        end)
        |> Map.new()

      # Recreate nodes with new IDs
      for node_data <- version.snapshot["nodes"] || [] do
        old_id = node_data["id"]
        new_id = Map.get(node_id_map, old_id)

        %Node{id: new_id, workflow_id: workflow.id}
        |> Node.changeset(%{
          type: node_data["type"],
          name: node_data["name"],
          position_x: node_data["position_x"],
          position_y: node_data["position_y"],
          config: node_data["config"]
        })
        |> Repo.insert!()
      end

      # Recreate edges with remapped IDs
      for edge_data <- version.snapshot["edges"] || [] do
        %Edge{workflow_id: workflow.id}
        |> Edge.changeset(%{
          source_node_id: Map.get(node_id_map, edge_data["source_node_id"]),
          target_node_id: Map.get(node_id_map, edge_data["target_node_id"]),
          source_handle: edge_data["source_handle"],
          target_handle: edge_data["target_handle"],
          condition: edge_data["condition"],
          label: edge_data["label"]
        })
        |> Repo.insert!()
      end

      # Update workflow metadata if present
      if version.snapshot["name"] do
        workflow
        |> Workflow.changeset(%{
          name: version.snapshot["name"],
          description: version.snapshot["description"]
        })
        |> Repo.update!()
      end

      # Create version snapshot of the restore
      create_version_snapshot(workflow, summary: "Restored from v#{version.version_number}")

      {:ok, get_workflow_with_graph!(workflow.id)}
    end)
  end

  # Helper to build snapshot from current workflow state
  defp build_snapshot(%Workflow{} = workflow) do
    %{
      "name" => workflow.name,
      "description" => workflow.description,
      "status" => workflow.status,
      "version" => workflow.version,
      "settings" => workflow.settings,
      "nodes" =>
        Enum.map(workflow.nodes, fn node ->
          %{
            "id" => node.id,
            "type" => node.type,
            "name" => node.name,
            "position_x" => node.position_x,
            "position_y" => node.position_y,
            "config" => node.config
          }
        end),
      "edges" =>
        Enum.map(workflow.edges, fn edge ->
          %{
            "id" => edge.id,
            "source_node_id" => edge.source_node_id,
            "target_node_id" => edge.target_node_id,
            "source_handle" => edge.source_handle,
            "target_handle" => edge.target_handle,
            "condition" => edge.condition,
            "label" => edge.label
          }
        end)
    }
  end

  ## Test Cases

  @doc """
  Lists all test cases for a workflow, ordered by name.
  """
  def list_test_cases(%Workflow{} = workflow) do
    TestCase
    |> where([t], t.workflow_id == ^workflow.id)
    |> order_by([t], asc: t.name)
    |> Repo.all()
  end

  @doc """
  Gets a single test case by ID.
  Raises `Ecto.NoResultsError` if not found.
  """
  def get_test_case!(id), do: Repo.get!(TestCase, id)

  @doc """
  Creates a test case for a workflow.
  """
  def create_test_case(%Workflow{} = workflow, attrs) do
    %TestCase{workflow_id: workflow.id}
    |> TestCase.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a test case.
  """
  def update_test_case(%TestCase{} = test_case, attrs) do
    test_case
    |> TestCase.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a test case.
  """
  def delete_test_case(%TestCase{} = test_case) do
    Repo.delete(test_case)
  end

  ## PubSub

  @doc """
  Subscribe to workflow updates.
  """
  def subscribe(workflow_id) do
    Phoenix.PubSub.subscribe(Agentic.PubSub, "workflow:#{workflow_id}")
  end

  defp broadcast_change({:ok, struct} = result, %Workflow{} = workflow, event) do
    Phoenix.PubSub.broadcast(
      Agentic.PubSub,
      "workflow:#{workflow.id}",
      {event, struct}
    )

    result
  end

  defp broadcast_change(error, _workflow, _event), do: error

  defp broadcast_change_for_node({:ok, _struct} = result, %Node{} = node, event) do
    Phoenix.PubSub.broadcast(
      Agentic.PubSub,
      "workflow:#{node.workflow_id}",
      {event, node}
    )

    result
  end

  defp broadcast_change_for_node(error, _node, _event), do: error
end
