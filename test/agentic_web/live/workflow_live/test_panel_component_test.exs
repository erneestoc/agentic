defmodule AgenticWeb.WorkflowLive.TestPanelComponentTest do
  use Agentic.ComponentCase, async: false

  alias AgenticWeb.WorkflowLive.TestPanelComponent
  alias Agentic.Workflows
  import Agentic.Factory

  describe "update/2" do
    test "assigns workflow and initializes default state" do
      workflow = insert(:workflow)

      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})

      assert socket.assigns.workflow.id == workflow.id
      assert socket.assigns.test_cases == []
      assert socket.assigns.selected_test_case == nil
      assert socket.assigns.test_input == "{}"
      assert socket.assigns.dry_run == true
      assert socket.assigns.running == false
      assert socket.assigns.results == nil
      assert socket.assigns.error == nil
      assert socket.assigns.show_save_modal == false
    end

    test "loads existing test cases" do
      workflow = insert(:workflow)

      {:ok, _test_case} =
        Workflows.create_test_case(workflow, %{
          name: "Test Case 1",
          input_data: %{"key" => "value"}
        })

      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})

      assert length(socket.assigns.test_cases) == 1
      assert hd(socket.assigns.test_cases).name == "Test Case 1"
    end

    test "accepts results from parent via send_update pattern" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})

      # Simulate parent pushing results via send_update (includes workflow)
      results = %{trace: [], result: %{output: "test"}}

      {:ok, socket} =
        update_component(TestPanelComponent, %{workflow: workflow, results: results}, socket)

      assert socket.assigns.results == results
      assert socket.assigns.running == false
      assert socket.assigns.error == nil
    end

    test "accepts error from parent via send_update pattern" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})

      # Simulate parent pushing error via send_update (includes workflow)
      {:ok, socket} =
        update_component(TestPanelComponent, %{workflow: workflow, error: "Test failed"}, socket)

      assert socket.assigns.error == "Test failed"
      assert socket.assigns.running == false
      assert socket.assigns.results == nil
    end
  end

  describe "handle_event/3 update_input" do
    test "updates test input" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})

      {:noreply, socket} =
        handle_component_event(
          TestPanelComponent,
          "update_input",
          %{"test_input" => ~s({"name": "test"})},
          socket
        )

      assert socket.assigns.test_input == ~s({"name": "test"})
    end
  end

  describe "handle_event/3 toggle_dry_run" do
    test "toggles dry run flag" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})
      assert socket.assigns.dry_run == true

      {:noreply, socket} =
        handle_component_event(TestPanelComponent, "toggle_dry_run", %{}, socket)

      assert socket.assigns.dry_run == false

      {:noreply, socket} =
        handle_component_event(TestPanelComponent, "toggle_dry_run", %{}, socket)

      assert socket.assigns.dry_run == true
    end
  end

  describe "handle_event/3 run_test" do
    test "sets running flag and sends message to parent" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})

      {:noreply, socket} =
        handle_component_event(TestPanelComponent, "run_test", %{}, socket)

      assert socket.assigns.running == true
      assert_received {:run_workflow_test, "{}", true}
    end
  end

  describe "handle_event/3 load_test_case" do
    test "loads selected test case into input" do
      workflow = insert(:workflow)

      {:ok, test_case} =
        Workflows.create_test_case(workflow, %{
          name: "Test Case 1",
          input_data: %{"key" => "value"}
        })

      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})

      {:noreply, socket} =
        handle_component_event(
          TestPanelComponent,
          "load_test_case",
          %{"id" => test_case.id},
          socket
        )

      assert socket.assigns.selected_test_case.id == test_case.id
      assert socket.assigns.test_input =~ "key"
      assert socket.assigns.test_input =~ "value"
    end

    test "clears selection with empty id" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})

      {:noreply, socket} =
        handle_component_event(
          TestPanelComponent,
          "load_test_case",
          %{"id" => ""},
          socket
        )

      assert socket.assigns.selected_test_case == nil
    end
  end

  describe "handle_event/3 save modal events" do
    test "show_save_modal sets flag to true" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})

      {:noreply, socket} =
        handle_component_event(TestPanelComponent, "show_save_modal", %{}, socket)

      assert socket.assigns.show_save_modal == true
    end

    test "hide_save_modal sets flag to false" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})
      socket = %{socket | assigns: Map.put(socket.assigns, :show_save_modal, true)}

      {:noreply, socket} =
        handle_component_event(TestPanelComponent, "hide_save_modal", %{}, socket)

      assert socket.assigns.show_save_modal == false
    end
  end

  describe "handle_event/3 save_test_case" do
    test "saves test case with valid JSON" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})
      socket = %{socket | assigns: Map.put(socket.assigns, :test_input, ~s({"name": "test"}))}

      {:noreply, socket} =
        handle_component_event(
          TestPanelComponent,
          "save_test_case",
          %{"name" => "My Test Case"},
          socket
        )

      assert length(socket.assigns.test_cases) == 1
      assert hd(socket.assigns.test_cases).name == "My Test Case"
      assert socket.assigns.show_save_modal == false
    end

    test "sets error with invalid JSON" do
      workflow = insert(:workflow)
      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})
      socket = %{socket | assigns: Map.put(socket.assigns, :test_input, "not valid json")}

      {:noreply, socket} =
        handle_component_event(
          TestPanelComponent,
          "save_test_case",
          %{"name" => "My Test Case"},
          socket
        )

      assert socket.assigns.error == "Invalid JSON"
    end
  end

  describe "handle_event/3 delete_test_case" do
    test "removes test case from list" do
      workflow = insert(:workflow)

      {:ok, test_case} =
        Workflows.create_test_case(workflow, %{name: "Test Case 1", input_data: %{}})

      {:ok, socket} = update_component(TestPanelComponent, %{workflow: workflow})
      assert length(socket.assigns.test_cases) == 1

      {:noreply, socket} =
        handle_component_event(
          TestPanelComponent,
          "delete_test_case",
          %{"id" => test_case.id},
          socket
        )

      assert socket.assigns.test_cases == []
    end
  end
end
