defmodule Agentic.ConversationsTest do
  use Agentic.DataCase, async: true

  import Agentic.Factory

  alias Agentic.Conversations
  alias Agentic.Conversations.{Conversation, Message}

  ## Conversations

  describe "list_conversations/1" do
    test "returns conversations for the given organization" do
      org = insert(:organization)
      conv1 = insert(:conversation, organization: org)
      conv2 = insert(:conversation, organization: org)

      result = Conversations.list_conversations(org)
      ids = Enum.map(result, & &1.id)
      assert conv1.id in ids
      assert conv2.id in ids
    end

    test "excludes conversations from other organizations" do
      org1 = insert(:organization)
      org2 = insert(:organization)
      insert(:conversation, organization: org1)
      insert(:conversation, organization: org2)

      result = Conversations.list_conversations(org1)
      assert length(result) == 1
    end

    test "filters by status" do
      org = insert(:organization)
      insert(:conversation, organization: org, status: "active")
      insert(:completed_conversation, organization: org)

      result = Conversations.list_conversations(org, status: "active")
      assert length(result) == 1
      assert hd(result).status == "active"
    end

    test "filters by channel" do
      org = insert(:organization)
      insert(:conversation, organization: org, channel: "web")
      insert(:conversation, organization: org, channel: "whatsapp")

      result = Conversations.list_conversations(org, channel: "web")
      assert length(result) == 1
      assert hd(result).channel == "web"
    end

    test "respects limit option" do
      org = insert(:organization)
      for _i <- 1..5, do: insert(:conversation, organization: org)

      result = Conversations.list_conversations(org, limit: 3)
      assert length(result) == 3
    end
  end

  describe "list_agent_conversations/1" do
    test "returns active conversations for an agent" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      insert(:conversation, organization: org, agent: agent, status: "active")
      insert(:conversation, organization: org, agent: agent, status: "waiting_input")
      insert(:conversation, organization: org, agent: agent, status: "completed")

      result = Conversations.list_agent_conversations(agent)
      assert length(result) == 2
    end
  end

  describe "get_conversation!/1" do
    test "returns the conversation with the given id" do
      conv = insert(:conversation)
      fetched = Conversations.get_conversation!(conv.id)
      assert fetched.id == conv.id
    end

    test "raises when conversation does not exist" do
      assert_raise Ecto.NoResultsError, fn ->
        Conversations.get_conversation!(Ecto.UUID.generate())
      end
    end
  end

  describe "get_conversation_with_messages!/1" do
    test "returns conversation with preloaded messages and agent" do
      org = insert(:organization)
      agent = insert(:agent, organization: org)
      conv = insert(:conversation, organization: org, agent: agent)
      insert(:message, conversation: conv)

      fetched = Conversations.get_conversation_with_messages!(conv.id)
      assert fetched.id == conv.id
      assert length(fetched.messages) == 1
      assert fetched.agent.id == agent.id
    end
  end

  describe "find_or_create_conversation/4" do
    test "creates a new conversation when none exists" do
      org = insert(:organization)

      assert {:ok, %Conversation{} = conv} =
               Conversations.find_or_create_conversation(org, "web", "ext-123")

      assert conv.channel == "web"
      assert conv.external_id == "ext-123"
      assert conv.organization_id == org.id
    end

    test "returns existing conversation when found" do
      org = insert(:organization)
      existing = insert(:conversation, organization: org, channel: "web", external_id: "ext-456")

      assert {:ok, found} = Conversations.find_or_create_conversation(org, "web", "ext-456")
      assert found.id == existing.id
    end
  end

  describe "create_conversation/2" do
    test "creates a conversation with valid attrs" do
      org = insert(:organization)
      attrs = %{channel: "web", external_id: "sess-1", status: "active"}

      assert {:ok, %Conversation{} = conv} = Conversations.create_conversation(org, attrs)
      assert conv.channel == "web"
      assert conv.organization_id == org.id
      assert conv.last_activity_at != nil
    end

    test "returns error with invalid attrs (missing channel)" do
      org = insert(:organization)
      assert {:error, changeset} = Conversations.create_conversation(org, %{})
      assert %{channel: ["can't be blank"]} = errors_on(changeset)
    end

    test "returns error with invalid channel" do
      org = insert(:organization)
      attrs = %{channel: "invalid_channel"}
      assert {:error, changeset} = Conversations.create_conversation(org, attrs)
      assert %{channel: ["is invalid"]} = errors_on(changeset)
    end
  end

  describe "update_conversation/2" do
    test "updates an existing conversation" do
      conv = insert(:conversation, status: "active")
      assert {:ok, updated} = Conversations.update_conversation(conv, %{status: "paused"})
      assert updated.status == "paused"
    end
  end

  describe "touch_activity/1" do
    test "updates the last_activity_at timestamp" do
      past = DateTime.add(DateTime.utc_now(), -3600, :second) |> DateTime.truncate(:second)
      conv = insert(:conversation, last_activity_at: past)

      assert {:ok, touched} = Conversations.touch_activity(conv)
      assert DateTime.compare(touched.last_activity_at, past) == :gt
    end
  end

  describe "update_state/2" do
    test "merges state updates" do
      conv = insert(:conversation, state: %{"step" => 1})
      assert {:ok, updated} = Conversations.update_state(conv, %{"step" => 2, "data" => "test"})
      assert updated.state == %{"step" => 2, "data" => "test"}
    end
  end

  describe "update_context/2" do
    test "merges context updates" do
      conv = insert(:conversation, context: %{"user_name" => "Alice"})

      assert {:ok, updated} =
               Conversations.update_context(conv, %{"user_email" => "alice@test.com"})

      assert updated.context == %{"user_name" => "Alice", "user_email" => "alice@test.com"}
    end
  end

  describe "complete_conversation/2" do
    test "marks a conversation as completed" do
      conv = insert(:conversation, status: "active")
      assert {:ok, completed} = Conversations.complete_conversation(conv)
      assert completed.status == "completed"
    end

    test "marks as completed with reason" do
      conv = insert(:conversation, status: "active", state: %{})
      assert {:ok, completed} = Conversations.complete_conversation(conv, "user_ended")
      assert completed.status == "completed"
      assert completed.state["completion_reason"] == "user_ended"
    end
  end

  describe "mark_abandoned/1" do
    test "marks a conversation as abandoned" do
      conv = insert(:conversation, status: "active")
      assert {:ok, abandoned} = Conversations.mark_abandoned(conv)
      assert abandoned.status == "abandoned"
    end
  end

  describe "pause_conversation/1" do
    test "pauses a conversation" do
      conv = insert(:conversation, status: "active")
      assert {:ok, paused} = Conversations.pause_conversation(conv)
      assert paused.status == "paused"
    end
  end

  describe "resume_conversation/1" do
    test "resumes a paused conversation" do
      conv = insert(:conversation, status: "paused")
      assert {:ok, resumed} = Conversations.resume_conversation(conv)
      assert resumed.status == "active"
    end
  end

  describe "delete_conversation/1" do
    test "deletes a conversation" do
      conv = insert(:conversation)
      assert {:ok, %Conversation{}} = Conversations.delete_conversation(conv)

      assert_raise Ecto.NoResultsError, fn ->
        Conversations.get_conversation!(conv.id)
      end
    end
  end

  describe "change_conversation/2" do
    test "returns a changeset" do
      conv = insert(:conversation)
      changeset = Conversations.change_conversation(conv, %{status: "paused"})
      assert %Ecto.Changeset{} = changeset
    end
  end

  ## Messages

  describe "list_messages/1" do
    test "returns messages for the given conversation" do
      conv = insert(:conversation)
      insert(:message, conversation: conv, role: "user", content: "Hello")
      insert(:assistant_message, conversation: conv)

      result = Conversations.list_messages(conv)
      assert length(result) == 2
    end

    test "respects limit option" do
      conv = insert(:conversation)
      for _i <- 1..5, do: insert(:message, conversation: conv)

      result = Conversations.list_messages(conv, limit: 3)
      assert length(result) == 3
    end
  end

  describe "get_message!/1" do
    test "returns the message with the given id" do
      msg = insert(:message)
      fetched = Conversations.get_message!(msg.id)
      assert fetched.id == msg.id
    end
  end

  describe "create_message/2" do
    test "creates a message with valid attrs" do
      conv = insert(:conversation)
      attrs = %{role: "user", content: "Hello there"}

      assert {:ok, %Message{} = msg} = Conversations.create_message(conv, attrs)
      assert msg.role == "user"
      assert msg.content == "Hello there"
      assert msg.conversation_id == conv.id
    end

    test "returns error with invalid role" do
      conv = insert(:conversation)
      attrs = %{role: "invalid_role", content: "test"}
      assert {:error, changeset} = Conversations.create_message(conv, attrs)
      assert %{role: ["is invalid"]} = errors_on(changeset)
    end

    test "returns error when missing content and tool data" do
      conv = insert(:conversation)
      attrs = %{role: "user"}
      assert {:error, changeset} = Conversations.create_message(conv, attrs)
      assert %{content: ["must have content, tool_calls, or tool_results"]} = errors_on(changeset)
    end
  end

  describe "delete_message/1" do
    test "deletes a message" do
      msg = insert(:message)
      assert {:ok, %Message{}} = Conversations.delete_message(msg)

      assert_raise Ecto.NoResultsError, fn ->
        Conversations.get_message!(msg.id)
      end
    end
  end

  describe "change_message/2" do
    test "returns a changeset" do
      msg = insert(:message)
      changeset = Conversations.change_message(msg, %{content: "new"})
      assert %Ecto.Changeset{} = changeset
    end
  end

  ## Inactive Conversations

  describe "list_inactive_conversations/1" do
    test "returns conversations inactive for the given duration" do
      old_time = DateTime.add(DateTime.utc_now(), -120, :minute) |> DateTime.truncate(:second)
      recent_time = DateTime.utc_now() |> DateTime.truncate(:second)

      insert(:conversation, status: "active", last_activity_at: old_time)
      insert(:conversation, status: "active", last_activity_at: recent_time)

      result = Conversations.list_inactive_conversations(60)
      assert length(result) == 1
    end

    test "excludes completed and abandoned conversations" do
      old_time = DateTime.add(DateTime.utc_now(), -120, :minute) |> DateTime.truncate(:second)
      insert(:conversation, status: "completed", last_activity_at: old_time)
      insert(:conversation, status: "abandoned", last_activity_at: old_time)

      result = Conversations.list_inactive_conversations(60)
      assert result == []
    end
  end
end
