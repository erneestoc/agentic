defmodule Agentic.NLBuilder do
  @moduledoc """
  The NLBuilder context manages natural language workflow building sessions.

  Sessions track the conversation between a user and the AI agent as they
  describe and refine a workflow in natural language.
  """

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.NLBuilder.Session
  alias Agentic.Accounts.{Organization, User}
  alias Agentic.Conversations
  alias Agentic.Workflows.Workflow

  @doc """
  Creates a new NL builder session with an associated conversation.

  ## Examples

      iex> create_session(org, user)
      {:ok, %Session{}}

      iex> create_session(org, user, %{context: %{"intent" => "webhook to email"}})
      {:ok, %Session{}}

  """
  def create_session(%Organization{} = org, %User{} = user, attrs \\ %{}) do
    # Create a conversation for this session
    conv_attrs = %{
      channel: "nl_builder",
      status: "active",
      user_id: user.id
    }

    with {:ok, conversation} <- Conversations.create_conversation(org, conv_attrs) do
      %Session{organization_id: org.id, user_id: user.id}
      |> Session.changeset(Map.put(attrs, :conversation_id, conversation.id))
      |> Repo.insert()
      |> case do
        {:ok, session} -> {:ok, Repo.preload(session, [:conversation])}
        error -> error
      end
    end
  end

  @doc """
  Gets a session by ID.

  Raises `Ecto.NoResultsError` if the Session does not exist.
  """
  def get_session!(id) do
    Session
    |> Repo.get!(id)
    |> Repo.preload([:conversation, :workflow])
  end

  @doc """
  Gets a session by ID for a specific organization.

  Raises `Ecto.NoResultsError` if the Session does not exist or belongs to a different org.
  """
  def get_session!(%Organization{} = org, id) do
    Session
    |> where([s], s.organization_id == ^org.id)
    |> Repo.get!(id)
    |> Repo.preload([:conversation, :workflow])
  end

  @doc """
  Lists sessions for an organization.

  ## Options

    * `:status` - Filter by status (e.g., "active", "completed", "abandoned")
    * `:user_id` - Filter by user ID
    * `:limit` - Maximum number of sessions to return (default: 20)

  ## Examples

      iex> list_sessions(org)
      [%Session{}, ...]

      iex> list_sessions(org, status: "active")
      [%Session{}, ...]

  """
  def list_sessions(%Organization{} = org, opts \\ []) do
    Session
    |> where([s], s.organization_id == ^org.id)
    |> filter_by_status(Keyword.get(opts, :status))
    |> filter_by_user(Keyword.get(opts, :user_id))
    |> order_by([s], desc: s.updated_at)
    |> limit(^Keyword.get(opts, :limit, 20))
    |> Repo.all()
    |> Repo.preload([:conversation, :workflow])
  end

  defp filter_by_status(query, nil), do: query
  defp filter_by_status(query, status), do: where(query, [s], s.status == ^status)

  defp filter_by_user(query, nil), do: query
  defp filter_by_user(query, user_id), do: where(query, [s], s.user_id == ^user_id)

  @doc """
  Updates a session.

  ## Examples

      iex> update_session(session, %{status: "completed"})
      {:ok, %Session{}}

  """
  def update_session(%Session{} = session, attrs) do
    session
    |> Session.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Links a workflow to the session after generation.

  Also marks the session as completed.

  ## Examples

      iex> link_workflow(session, workflow)
      {:ok, %Session{status: "completed", workflow_id: "..."}}

  """
  def link_workflow(%Session{} = session, %Workflow{} = workflow) do
    update_session(session, %{workflow_id: workflow.id, status: "completed"})
  end

  @doc """
  Stores plan or context data in the session.

  ## Examples

      iex> update_context(session, :plan, %{nodes: [...], edges: [...]})
      {:ok, %Session{}}

      iex> update_context(session, :clarifications, ["uses webhook trigger"])
      {:ok, %Session{}}

  """
  def update_context(%Session{} = session, key, value) when is_atom(key) do
    context = Map.put(session.context || %{}, to_string(key), value)
    update_session(session, %{context: context})
  end

  @doc """
  Marks a session as abandoned.

  ## Examples

      iex> abandon_session(session)
      {:ok, %Session{status: "abandoned"}}

  """
  def abandon_session(%Session{} = session) do
    update_session(session, %{status: "abandoned"})
  end

  @doc """
  Gets the session associated with a conversation.

  Returns `nil` if no session is linked to this conversation.
  """
  def get_session_by_conversation(conversation_id) do
    Session
    |> where([s], s.conversation_id == ^conversation_id)
    |> Repo.one()
    |> case do
      nil -> nil
      session -> Repo.preload(session, [:conversation, :workflow])
    end
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking session changes.
  """
  def change_session(%Session{} = session, attrs \\ %{}) do
    Session.changeset(session, attrs)
  end
end
