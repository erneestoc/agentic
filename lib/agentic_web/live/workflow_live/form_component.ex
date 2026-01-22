defmodule AgenticWeb.WorkflowLive.FormComponent do
  use AgenticWeb, :live_component

  alias Agentic.Workflows

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.header>
        <%= @title %>
        <:subtitle>Configure your workflow settings</:subtitle>
      </.header>

      <.simple_form
        for={@form}
        id="workflow-form"
        phx-target={@myself}
        phx-change="validate"
        phx-submit="save"
      >
        <.input field={@form[:name]} type="text" label="Name" placeholder="My Workflow" />
        <.input
          field={@form[:description]}
          type="textarea"
          label="Description"
          placeholder="Describe what this workflow does..."
        />
        <.input
          field={@form[:status]}
          type="select"
          label="Status"
          options={[{"Draft", "draft"}, {"Active", "active"}, {"Paused", "paused"}]}
        />
        <:actions>
          <.button phx-disable-with="Saving...">Save Workflow</.button>
        </:actions>
      </.simple_form>
    </div>
    """
  end

  @impl true
  def update(%{workflow: workflow} = assigns, socket) do
    changeset = Workflows.change_workflow(workflow)

    {:ok,
     socket
     |> assign(assigns)
     |> assign_form(changeset)}
  end

  @impl true
  def handle_event("validate", %{"workflow" => workflow_params}, socket) do
    changeset =
      socket.assigns.workflow
      |> Workflows.change_workflow(workflow_params)
      |> Map.put(:action, :validate)

    {:noreply, assign_form(socket, changeset)}
  end

  def handle_event("save", %{"workflow" => workflow_params}, socket) do
    save_workflow(socket, socket.assigns.action, workflow_params)
  end

  defp save_workflow(socket, :edit, workflow_params) do
    case Workflows.update_workflow(socket.assigns.workflow, workflow_params) do
      {:ok, workflow} ->
        notify_parent({:saved, workflow})

        {:noreply,
         socket
         |> put_flash(:info, "Workflow updated successfully")
         |> push_patch(to: socket.assigns.patch)}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  defp save_workflow(socket, :new, workflow_params) do
    case Workflows.create_workflow(socket.assigns.organization, workflow_params) do
      {:ok, workflow} ->
        notify_parent({:saved, workflow})

        {:noreply,
         socket
         |> put_flash(:info, "Workflow created successfully")
         |> push_patch(to: socket.assigns.patch)}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  defp assign_form(socket, %Ecto.Changeset{} = changeset) do
    assign(socket, :form, to_form(changeset))
  end

  defp notify_parent(msg), do: send(self(), {__MODULE__, msg})
end
