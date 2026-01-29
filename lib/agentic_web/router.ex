defmodule AgenticWeb.Router do
  use AgenticWeb, :router

  import AgenticWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {AgenticWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", AgenticWeb do
    pipe_through :browser

    get "/", PageController, :home
  end

  # Webhook endpoints (no auth required)
  scope "/api/webhooks", AgenticWeb do
    pipe_through :api

    # Integration webhooks (WhatsApp, etc.)
    get "/:token", WebhookController, :verify
    post "/:token", WebhookController, :receive

    # Twilio SMS webhook
    post "/sms/:token", WebhookController, :receive_sms

    # Workflow trigger webhooks
    post "/trigger/:token", WebhookController, :trigger_workflow

    # SendGrid inbound parse webhook
    post "/email/inbound", WebhookController, :receive_email

    # Slack Events API
    post "/slack/events", WebhookController, :receive_slack

    # Stripe webhooks (dedicated endpoint with credential-based routing)
    post "/stripe/:credential_id", WebhookController, :receive_stripe
  end

  # Slack OAuth (separate scope for browser-based OAuth flow)
  scope "/api/slack", AgenticWeb do
    pipe_through [:browser]

    get "/oauth/authorize", SlackOAuthController, :authorize
    get "/oauth/callback", SlackOAuthController, :callback
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:agentic, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: AgenticWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", AgenticWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    get "/users/register", UserRegistrationController, :new
    post "/users/register", UserRegistrationController, :create
  end

  scope "/", AgenticWeb do
    pipe_through [:browser, :require_authenticated_user]

    get "/users/settings", UserSettingsController, :edit
    put "/users/settings", UserSettingsController, :update
    get "/users/settings/confirm-email/:token", UserSettingsController, :confirm_email

    live_session :authenticated,
      on_mount: [
        {AgenticWeb.UserAuth, :ensure_authenticated},
        {AgenticWeb.Live.Hooks, :assign_current_path}
      ],
      layout: {AgenticWeb.Layouts, :app} do
      # NL Builder - Create with AI
      live "/create", CreateLive, :index

      # Automations
      live "/workflows", WorkflowLive.Index, :index
      live "/workflows/new", WorkflowLive.Index, :new
      live "/workflows/:id/edit", WorkflowLive.Index, :edit
      live "/workflows/:id/builder", WorkflowLive.Builder, :builder

      # Template Library
      live "/templates", TemplateBrowserLive

      # Agents
      live "/agents", AgentLive.Index, :index
      live "/agents/new", AgentLive.Index, :new
      live "/agents/:id/edit", AgentLive.Index, :edit
      live "/agents/:id", AgentLive.Show, :show

      # Conversations
      live "/conversations", ConversationLive.Index, :index
      live "/conversations/:id", ConversationLive.Show, :show

      # Integrations
      live "/integrations", IntegrationLive.Index, :index
      live "/integrations/new", IntegrationLive.Index, :new
      live "/integrations/:id", IntegrationLive.Show, :show

      # Executions
      live "/executions", ExecutionLive.Index, :index
      live "/executions/:id", ExecutionLive.Show, :show

      # Resources (usage/billing)
      live "/resources", ResourcesLive.Index, :index

      # Knowledge Bases
      live "/knowledge", KnowledgeLive.Index, :index
      live "/knowledge/:id", KnowledgeLive.Show, :show

      # Dashboard
      live "/dashboard", DashboardLive.Index, :index
    end
  end

  scope "/", AgenticWeb do
    pipe_through [:browser]

    get "/users/log-in", UserSessionController, :new
    get "/users/log-in/:token", UserSessionController, :confirm
    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
