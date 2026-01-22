defmodule AgenticWeb.Live.Hooks do
  @moduledoc """
  LiveView hooks for common functionality.
  """

  import Phoenix.Component
  import Phoenix.LiveView

  def on_mount(:assign_current_path, _params, _session, socket) do
    {:cont,
     socket
     |> attach_hook(:save_request_path, :handle_params, fn _params, url, socket ->
       {:cont, assign(socket, :current_path, URI.parse(url).path)}
     end)}
  end
end
