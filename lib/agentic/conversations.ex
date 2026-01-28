defmodule Agentic.Conversations do
  @moduledoc """
  The Conversations context manages conversations and messages
  between users and AI agents.
  """

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.Conversations.{Conversation, Message, ConversationServer}
  alias Agentic.Accounts.Organization
  alias Agentic.Agents.Agent

  ## Conversations

  @doc """
  Lists all conversations for an organization.
  """
  def list_conversations(%Organization{} = org, opts \\ []) do
    Conversation
    |> where([c], c.organization_id == ^org.id)
    |> filter_by_status(Keyword.get(opts, :status))
    |> filter_by_channel(Keyword.get(opts, :channel))
    |> order_by([c], desc: c.last_activity_at)
    |> limit(^Keyword.get(opts, :limit, 50))
    |> Repo.all()
  end

  defp filter_by_status(query, nil), do: query
  defp filter_by_status(query, status), do: where(query, [c], c.status == ^status)

  defp filter_by_channel(query, nil), do: query
  defp filter_by_channel(query, channel), do: where(query, [c], c.channel == ^channel)

  @doc """
  Lists active conversations for an agent.
  """
  def list_agent_conversations(%Agent{} = agent) do
    Conversation
    |> where([c], c.agent_id == ^agent.id and c.status in ["active", "waiting_input"])
    |> order_by([c], desc: c.last_activity_at)
    |> Repo.all()
  end

  @doc """
  Gets a single conversation.

  Raises `Ecto.NoResultsError` if the Conversation does not exist.
  """
  def get_conversation!(id), do: Repo.get!(Conversation, id)

  @doc """
  Gets a conversation with messages preloaded.
  """
  def get_conversation_with_messages!(id) do
    Conversation
    |> preload([:messages, :agent])
    |> Repo.get!(id)
  end

  @doc """
  Finds or creates a conversation by external ID and channel.
  """
  def find_or_create_conversation(%Organization{} = org, channel, external_id, attrs \\ %{}) do
    case Repo.get_by(Conversation, channel: channel, external_id: external_id) do
      nil ->
        create_conversation(org, Map.merge(attrs, %{channel: channel, external_id: external_id}))

      conversation ->
        {:ok, conversation}
    end
  end

  @doc """
  Creates a conversation.
  """
  def create_conversation(%Organization{} = org, attrs) do
    now = DateTime.utc_now(:second)

    %Conversation{organization_id: org.id, last_activity_at: now}
    |> Conversation.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a conversation.
  """
  def update_conversation(%Conversation{} = conversation, attrs) do
    conversation
    |> Conversation.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Updates the last activity timestamp.
  """
  def touch_activity(%Conversation{} = conversation) do
    update_conversation(conversation, %{last_activity_at: DateTime.utc_now(:second)})
  end

  @doc """
  Updates the conversation state (for stateful conversations).
  """
  def update_state(%Conversation{} = conversation, state_updates) do
    new_state = Map.merge(conversation.state || %{}, state_updates)
    update_conversation(conversation, %{state: new_state})
  end

  @doc """
  Updates the conversation context (persistent data).
  """
  def update_context(%Conversation{} = conversation, context_updates) do
    new_context = Map.merge(conversation.context || %{}, context_updates)
    update_conversation(conversation, %{context: new_context})
  end

  @doc """
  Marks a conversation as completed.
  """
  def complete_conversation(%Conversation{} = conversation, reason \\ nil) do
    attrs = %{status: "completed"}

    attrs =
      if reason,
        do:
          Map.put(attrs, :state, Map.put(conversation.state || %{}, "completion_reason", reason)),
        else: attrs

    update_conversation(conversation, attrs)
  end

  @doc """
  Marks a conversation as abandoned.
  """
  def mark_abandoned(%Conversation{} = conversation) do
    update_conversation(conversation, %{status: "abandoned"})
  end

  @doc """
  Pauses a conversation.
  """
  def pause_conversation(%Conversation{} = conversation) do
    update_conversation(conversation, %{status: "paused"})
  end

  @doc """
  Resumes a paused conversation.
  """
  def resume_conversation(%Conversation{} = conversation) do
    update_conversation(conversation, %{status: "active"})
  end

  @doc """
  Deletes a conversation.
  """
  def delete_conversation(%Conversation{} = conversation) do
    Repo.delete(conversation)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking conversation changes.
  """
  def change_conversation(%Conversation{} = conversation, attrs \\ %{}) do
    Conversation.changeset(conversation, attrs)
  end

  ## Messages

  @doc """
  Lists all messages for a conversation.
  """
  def list_messages(%Conversation{} = conversation, opts \\ []) do
    Message
    |> where([m], m.conversation_id == ^conversation.id)
    |> order_by([m], asc: m.inserted_at)
    |> limit(^Keyword.get(opts, :limit, 100))
    |> Repo.all()
  end

  @doc """
  Gets a single message.
  """
  def get_message!(id), do: Repo.get!(Message, id)

  @doc """
  Creates a message.
  """
  def create_message(%Conversation{} = conversation, attrs) do
    %Message{conversation_id: conversation.id}
    |> Message.changeset(attrs)
    |> Repo.insert()
    |> broadcast_message(conversation)
  end

  @doc """
  Deletes a message.
  """
  def delete_message(%Message{} = message) do
    Repo.delete(message)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking message changes.
  """
  def change_message(%Message{} = message, attrs \\ %{}) do
    Message.changeset(message, attrs)
  end

  ## Conversation Server Management

  @doc """
  Starts a conversation server for live interaction.
  """
  def start_conversation_server(%Conversation{} = conversation) do
    case DynamicSupervisor.start_child(
           Agentic.ConversationSupervisor,
           {ConversationServer, conversation.id}
         ) do
      {:ok, pid} -> {:ok, pid}
      {:error, {:already_started, pid}} -> {:ok, pid}
      error -> error
    end
  end

  @doc """
  Stops a conversation server.
  """
  def stop_conversation_server(%Conversation{} = conversation) do
    case Registry.lookup(Agentic.ConversationRegistry, conversation.id) do
      [{pid, _}] ->
        DynamicSupervisor.terminate_child(Agentic.ConversationSupervisor, pid)

      [] ->
        :ok
    end
  end

  @doc """
  Checks if a conversation server is running.
  """
  def server_running?(%Conversation{} = conversation) do
    case Registry.lookup(Agentic.ConversationRegistry, conversation.id) do
      [{_pid, _}] -> true
      [] -> false
    end
  end

  ## Abandoned Conversation Queries

  @doc """
  Lists conversations that have been inactive for the given duration.
  """
  def list_inactive_conversations(minutes) do
    cutoff = DateTime.add(DateTime.utc_now(), -minutes, :minute)

    Conversation
    |> where([c], c.status in ["active", "waiting_input"])
    |> where([c], c.last_activity_at < ^cutoff)
    |> Repo.all()
  end

  ## PubSub

  @doc """
  Subscribe to conversation updates.
  """
  def subscribe(conversation_id) do
    Phoenix.PubSub.subscribe(Agentic.PubSub, "conversation:#{conversation_id}")
  end

  defp broadcast_message({:ok, message} = result, conversation) do
    Phoenix.PubSub.broadcast(
      Agentic.PubSub,
      "conversation:#{conversation.id}",
      {:new_message, message}
    )

    result
  end

  defp broadcast_message(error, _conversation), do: error
end
