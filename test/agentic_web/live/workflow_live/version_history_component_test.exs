defmodule AgenticWeb.WorkflowLive.VersionHistoryComponentTest do
  use Agentic.ComponentCase, async: false

  alias AgenticWeb.WorkflowLive.VersionHistoryComponent
  alias Agentic.Workflows
  import Agentic.Factory

  describe "update/2" do
    test "assigns workflow and initializes empty state" do
      workflow = insert(:workflow)
      assigns = %{workflow: workflow}

      {:ok, socket} = update_component(VersionHistoryComponent, assigns)

      assert socket.assigns.workflow.id == workflow.id
      assert socket.assigns.versions == []
      assert socket.assigns.selected_version == nil
      assert socket.assigns.diff_data == nil
      assert socket.assigns.show_restore_modal == false
    end

    test "loads existing versions for workflow" do
      workflow = insert(:workflow)
      # Create a version
      {:ok, _version} = Workflows.create_version_snapshot(workflow, summary: "Test version")

      {:ok, socket} = update_component(VersionHistoryComponent, %{workflow: workflow})

      assert length(socket.assigns.versions) == 1
      assert hd(socket.assigns.versions).change_summary == "Test version"
    end
  end

  describe "handle_event/3 select_version" do
    test "selects version and generates diff data" do
      workflow = insert(:workflow)
      {:ok, version} = Workflows.create_version_snapshot(workflow, summary: "Test version")

      {:ok, socket} = update_component(VersionHistoryComponent, %{workflow: workflow})

      {:noreply, socket} =
        handle_component_event(
          VersionHistoryComponent,
          "select_version",
          %{"id" => version.id},
          socket
        )

      assert socket.assigns.selected_version.id == version.id
      assert socket.assigns.diff_data != nil
    end
  end

  describe "handle_event/3 modal events" do
    test "show_restore_modal sets flag to true" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(VersionHistoryComponent, %{workflow: workflow})

      {:noreply, socket} =
        handle_component_event(
          VersionHistoryComponent,
          "show_restore_modal",
          %{},
          socket
        )

      assert socket.assigns.show_restore_modal == true
    end

    test "hide_restore_modal sets flag to false" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(VersionHistoryComponent, %{workflow: workflow})
      # Set modal to open first
      socket = %{socket | assigns: Map.put(socket.assigns, :show_restore_modal, true)}

      {:noreply, socket} =
        handle_component_event(
          VersionHistoryComponent,
          "hide_restore_modal",
          %{},
          socket
        )

      assert socket.assigns.show_restore_modal == false
    end
  end

  describe "handle_event/3 create_version" do
    test "creates new version and adds to list" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(VersionHistoryComponent, %{workflow: workflow})

      {:noreply, socket} =
        handle_component_event(
          VersionHistoryComponent,
          "create_version",
          %{},
          socket
        )

      assert length(socket.assigns.versions) == 1
      assert hd(socket.assigns.versions).change_summary == "Manual save"
    end
  end

  describe "handle_event/3 restore_version" do
    test "restores selected version and sends message to parent" do
      workflow = insert(:workflow)
      {:ok, version} = Workflows.create_version_snapshot(workflow, summary: "Original")
      # Modify workflow
      Workflows.update_workflow(workflow, %{name: "Modified Name"})

      {:ok, socket} = update_component(VersionHistoryComponent, %{workflow: workflow})
      # Select version
      {:noreply, socket} =
        handle_component_event(
          VersionHistoryComponent,
          "select_version",
          %{"id" => version.id},
          socket
        )

      {:noreply, socket} =
        handle_component_event(
          VersionHistoryComponent,
          "restore_version",
          %{},
          socket
        )

      assert socket.assigns.show_restore_modal == false
      # Should have received message
      assert_received {:workflow_restored, _restored_workflow}
    end
  end
end
