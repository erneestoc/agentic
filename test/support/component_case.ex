defmodule Agentic.ComponentCase do
  @moduledoc """
  Test helper for testing LiveComponents in isolation.

  Provides utilities for:
  - Creating component sockets with assigns
  - Calling update/2 and handle_event/3 callbacks directly
  - Asserting on socket.assigns changes

  ## Usage

      defmodule MyComponentTest do
        use Agentic.ComponentCase, async: true

        alias MyApp.MyComponent

        test "update/2 sets assigns" do
          {:ok, socket} = update_component(MyComponent, %{name: "test"})
          assert socket.assigns.name == "test"
        end

        test "handle_event/3 processes events" do
          {:ok, socket} = update_component(MyComponent, %{count: 0})
          {:noreply, socket} = handle_component_event(MyComponent, "increment", %{}, socket)
          assert socket.assigns.count == 1
        end
      end

  This approach tests component logic without requiring full LiveView rendering,
  which is sufficient for coverage and faster to execute.
  """

  use ExUnit.CaseTemplate

  alias Phoenix.LiveView.Socket

  using do
    quote do
      import Agentic.ComponentCase
      import Phoenix.LiveViewTest
      alias Phoenix.LiveView.Socket
    end
  end

  setup tags do
    Agentic.DataCase.setup_sandbox(tags)
    :ok
  end

  @doc """
  Creates a socket with initial assigns for component testing.

  The socket includes the required `__changed__` tracking map for Phoenix.LiveView.

  ## Examples

      socket = component_socket()
      socket = component_socket(%{workflow: workflow, user: user})

  """
  def component_socket(assigns \\ %{}) do
    %Socket{
      assigns: Map.merge(%{__changed__: %{}, flash: %{}}, assigns),
      endpoint: AgenticWeb.Endpoint,
      view: AgenticWeb.TestLive,
      private: %{lifecycle: %{handle_event: []}, live_temp: %{}}
    }
  end

  @doc """
  Calls a component's update/2 callback and returns the updated socket.

  ## Examples

      {:ok, socket} = update_component(MyComponent, %{name: "test"})
      {:ok, socket} = update_component(MyComponent, %{name: "test"}, existing_socket)

  """
  def update_component(module, assigns, socket \\ nil) do
    socket = socket || component_socket()
    module.update(assigns, socket)
  end

  @doc """
  Calls a component's handle_event/3 callback.

  ## Examples

      {:noreply, socket} = handle_component_event(MyComponent, "click", %{}, socket)
      {:reply, map, socket} = handle_component_event(MyComponent, "query", %{"q" => "test"}, socket)

  """
  def handle_component_event(module, event, params, socket) do
    module.handle_event(event, params, socket)
  end
end
