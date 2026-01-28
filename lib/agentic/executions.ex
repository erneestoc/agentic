defmodule Agentic.Executions do
  @moduledoc """
  The Executions context manages workflow execution instances
  and node execution tracking.
  """

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.Executions.{WorkflowExecution, NodeExecution}
  alias Agentic.Workflows.{Workflow, Trigger}
  alias Agentic.Accounts.Organization

  ## Workflow Executions

  @doc """
  Lists executions for an organization.
  """
  def list_executions(%Organization{} = org, opts \\ []) do
    WorkflowExecution
    |> where([e], e.organization_id == ^org.id)
    |> filter_by_status(Keyword.get(opts, :status))
    |> filter_by_workflow(Keyword.get(opts, :workflow_id))
    |> order_by([e], desc: e.inserted_at)
    |> limit(^Keyword.get(opts, :limit, 50))
    |> Repo.all()
  end

  defp filter_by_status(query, nil), do: query
  defp filter_by_status(query, status), do: where(query, [e], e.status == ^status)

  defp filter_by_workflow(query, nil), do: query

  defp filter_by_workflow(query, workflow_id),
    do: where(query, [e], e.workflow_id == ^workflow_id)

  @doc """
  Lists executions for a specific workflow.
  """
  def list_workflow_executions(%Workflow{} = workflow, opts \\ []) do
    WorkflowExecution
    |> where([e], e.workflow_id == ^workflow.id)
    |> order_by([e], desc: e.inserted_at)
    |> limit(^Keyword.get(opts, :limit, 50))
    |> Repo.all()
  end

  @doc """
  Gets a single workflow execution.

  Raises `Ecto.NoResultsError` if the WorkflowExecution does not exist.
  """
  def get_execution!(id), do: Repo.get!(WorkflowExecution, id)

  @doc """
  Gets an execution with all node executions preloaded.
  """
  def get_execution_with_details!(id) do
    WorkflowExecution
    |> preload([:workflow, :trigger, node_executions: :node])
    |> Repo.get!(id)
  end

  @doc """
  Creates a workflow execution.
  """
  def create_execution(%Workflow{} = workflow, attrs \\ %{}) do
    %WorkflowExecution{
      workflow_id: workflow.id,
      organization_id: workflow.organization_id
    }
    |> WorkflowExecution.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Creates an execution from a trigger.
  """
  def create_execution_from_trigger(%Trigger{} = trigger, trigger_data) do
    workflow = Agentic.Workflows.get_workflow!(trigger.workflow_id)

    attrs = %{
      trigger_id: trigger.id,
      trigger_data: trigger_data,
      status: "pending"
    }

    create_execution(workflow, attrs)
  end

  @doc """
  Starts an execution (marks as running).
  """
  def start_execution(%WorkflowExecution{} = execution) do
    update_execution(execution, %{
      status: "running",
      started_at: DateTime.utc_now(:second)
    })
  end

  @doc """
  Completes an execution successfully.
  """
  def complete_execution(%WorkflowExecution{} = execution, result \\ %{}) do
    update_execution(execution, %{
      status: "completed",
      result: result,
      completed_at: DateTime.utc_now(:second)
    })
  end

  @doc """
  Fails an execution.
  """
  def fail_execution(%WorkflowExecution{} = execution, error) do
    update_execution(execution, %{
      status: "failed",
      error: error,
      completed_at: DateTime.utc_now(:second)
    })
  end

  @doc """
  Cancels an execution.
  """
  def cancel_execution(%WorkflowExecution{} = execution) do
    update_execution(execution, %{
      status: "cancelled",
      completed_at: DateTime.utc_now(:second)
    })
  end

  @doc """
  Updates an execution.
  """
  def update_execution(%WorkflowExecution{} = execution, attrs) do
    execution
    |> WorkflowExecution.changeset(attrs)
    |> Repo.update()
    |> broadcast_update()
  end

  @doc """
  Updates the execution context.
  """
  def update_context(%WorkflowExecution{} = execution, context_updates) do
    new_context = Map.merge(execution.context || %{}, context_updates)
    update_execution(execution, %{context: new_context})
  end

  @doc """
  Deletes an execution.
  """
  def delete_execution(%WorkflowExecution{} = execution) do
    Repo.delete(execution)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking execution changes.
  """
  def change_execution(%WorkflowExecution{} = execution, attrs \\ %{}) do
    WorkflowExecution.changeset(execution, attrs)
  end

  ## Node Executions

  @doc """
  Lists node executions for an execution.
  """
  def list_node_executions(%WorkflowExecution{} = execution) do
    NodeExecution
    |> where([n], n.execution_id == ^execution.id)
    |> preload(:node)
    |> order_by([n], asc: n.started_at)
    |> Repo.all()
  end

  @doc """
  Gets a single node execution.
  """
  def get_node_execution!(id), do: Repo.get!(NodeExecution, id)

  @doc """
  Creates a node execution.
  """
  def create_node_execution(%WorkflowExecution{} = execution, node_id, input \\ %{}) do
    %NodeExecution{
      execution_id: execution.id,
      node_id: node_id,
      input: input
    }
    |> NodeExecution.changeset(%{})
    |> Repo.insert()
  end

  @doc """
  Starts a node execution.
  """
  def start_node_execution(%NodeExecution{} = node_execution) do
    update_node_execution(node_execution, %{
      status: "running",
      started_at: DateTime.utc_now(:second)
    })
  end

  @doc """
  Completes a node execution successfully.
  """
  def complete_node_execution(%NodeExecution{} = node_execution, output \\ %{}) do
    update_node_execution(node_execution, %{
      status: "completed",
      output: output,
      completed_at: DateTime.utc_now(:second)
    })
  end

  @doc """
  Fails a node execution.
  """
  def fail_node_execution(%NodeExecution{} = node_execution, error) do
    update_node_execution(node_execution, %{
      status: "failed",
      error: error,
      completed_at: DateTime.utc_now(:second)
    })
  end

  @doc """
  Skips a node execution.
  """
  def skip_node_execution(%NodeExecution{} = node_execution) do
    update_node_execution(node_execution, %{
      status: "skipped",
      completed_at: DateTime.utc_now(:second)
    })
  end

  @doc """
  Updates a node execution.
  """
  def update_node_execution(%NodeExecution{} = node_execution, attrs) do
    node_execution
    |> NodeExecution.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a node execution.
  """
  def delete_node_execution(%NodeExecution{} = node_execution) do
    Repo.delete(node_execution)
  end

  ## Statistics

  def count_executions_by_workflow(%Organization{} = org) do
    WorkflowExecution
    |> where([e], e.organization_id == ^org.id)
    |> group_by([e], e.workflow_id)
    |> select([e], {e.workflow_id, count(e.id)})
    |> Repo.all()
    |> Enum.into(%{})
  end

  @doc """
  Gets execution statistics for an organization.
  """
  def get_execution_stats(%Organization{} = org, days \\ 7) do
    since = DateTime.add(DateTime.utc_now(), -days, :day)

    stats =
      WorkflowExecution
      |> where([e], e.organization_id == ^org.id)
      |> where([e], e.inserted_at >= ^since)
      |> group_by([e], e.status)
      |> select([e], {e.status, count(e.id)})
      |> Repo.all()
      |> Enum.into(%{})

    %{
      total: Enum.sum(Map.values(stats)),
      completed: Map.get(stats, "completed", 0),
      failed: Map.get(stats, "failed", 0),
      running: Map.get(stats, "running", 0),
      pending: Map.get(stats, "pending", 0)
    }
  end

  ## PubSub

  @doc """
  Subscribe to execution updates.
  """
  def subscribe(execution_id) do
    Phoenix.PubSub.subscribe(Agentic.PubSub, "execution:#{execution_id}")
  end

  defp broadcast_update({:ok, execution} = result) do
    Phoenix.PubSub.broadcast(
      Agentic.PubSub,
      "execution:#{execution.id}",
      {:execution_updated, execution}
    )

    result
  end

  defp broadcast_update(error), do: error
end
