defmodule AgenticWeb.IntegrationLive.Index do
  use AgenticWeb, :live_view

  alias Agentic.Integrations
  alias AgenticWeb.Live.Helpers

  @impl true
  def mount(_params, _session, socket) do
    org = Helpers.get_current_organization(socket)
    integrations = if org, do: Integrations.list_integrations(org), else: []

    {:ok,
     socket
     |> assign(:page_title, "Connections")
     |> assign(:organization, org)
     |> assign(:integrations, integrations)}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :new, _params) do
    assign(socket, :page_title, "New Connection")
  end

  defp apply_action(socket, :index, _params) do
    socket
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="container mx-auto px-4 py-8">
      <div class="flex justify-between items-center mb-8">
        <div>
          <h1 class="text-3xl font-bold">Connections</h1>
          <p class="text-base-content/60 mt-1">
            Connect to messaging platforms, APIs, and external services
          </p>
        </div>
        <.link patch={~p"/integrations/new"} class="btn btn-primary">
          New Connection
        </.link>
      </div>

      <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
        <%= for integration <- @integrations do %>
          <div class="card bg-base-100 shadow-xl">
            <div class="card-body">
              <h2 class="card-title">
                {integration.name}
                <span class={"badge #{type_badge_class(integration.type)}"}>
                  {integration.type}
                </span>
              </h2>
              <div class="flex items-center gap-2">
                <span class={"badge badge-sm #{status_badge_class(integration.status)}"}>
                  {integration.status}
                </span>
              </div>
              <div class="card-actions justify-end mt-4">
                <.link navigate={~p"/integrations/#{integration}"} class="btn btn-sm btn-primary">
                  Configure
                </.link>
              </div>
            </div>
          </div>
        <% end %>

        <%= if @integrations == [] do %>
          <div class="col-span-full text-center py-12 text-gray-500">
            <p class="text-lg">No connections yet</p>
            <p class="text-sm">Connect WhatsApp, email, APIs, and more</p>
          </div>
        <% end %>
      </div>

      <.modal
        :if={@live_action == :new}
        id="integration-modal"
        show
        on_cancel={JS.patch(~p"/integrations")}
      >
        <.header>Add Connection</.header>
        <p class="text-base-content/60 text-sm mb-4">Choose a service to connect</p>

        <h3 class="font-semibold text-sm text-base-content/60 uppercase mb-2">Messaging Channels</h3>
        <div class="grid grid-cols-2 gap-4 mb-6">
          <button class="btn btn-outline btn-lg h-auto py-6 flex-col gap-2">
            <.icon name="hero-chat-bubble-left-right" class="w-8 h-8 text-green-600" />
            <span>WhatsApp</span>
            <span class="text-xs text-base-content/50">Business API</span>
          </button>
          <button class="btn btn-outline btn-lg h-auto py-6 flex-col gap-2">
            <.icon name="hero-envelope" class="w-8 h-8 text-blue-600" />
            <span>Email</span>
            <span class="text-xs text-base-content/50">IMAP/SMTP</span>
          </button>
        </div>

        <h3 class="font-semibold text-sm text-base-content/60 uppercase mb-2">APIs & Services</h3>
        <div class="grid grid-cols-2 gap-4">
          <button class="btn btn-outline btn-lg h-auto py-6 flex-col gap-2">
            <.icon name="hero-globe-alt" class="w-8 h-8 text-purple-600" />
            <span>HTTP/REST</span>
            <span class="text-xs text-base-content/50">Any API</span>
          </button>
          <button class="btn btn-outline btn-lg h-auto py-6 flex-col gap-2">
            <.icon name="hero-circle-stack" class="w-8 h-8 text-orange-600" />
            <span>Database</span>
            <span class="text-xs text-base-content/50">PostgreSQL, MySQL</span>
          </button>
        </div>
      </.modal>
    </div>
    """
  end

  defp type_badge_class("whatsapp"), do: "badge-success"
  defp type_badge_class("email"), do: "badge-info"
  defp type_badge_class("http"), do: "badge-warning"
  defp type_badge_class(_), do: "badge-ghost"

  defp status_badge_class("active"), do: "badge-success"
  defp status_badge_class("inactive"), do: "badge-ghost"
  defp status_badge_class("error"), do: "badge-error"
  defp status_badge_class(_), do: "badge-ghost"
end
