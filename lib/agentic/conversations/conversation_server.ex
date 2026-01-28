defmodule Agentic.Conversations.ConversationServer do
  @moduledoc """
  A GenStateMachine for managing stateful conversations.
  Each conversation has its own server process that maintains
  conversation state and handles message processing.
  """

  use GenStateMachine, callback_mode: [:handle_event_function, :state_enter]

  alias Agentic.Conversations
  alias Agentic.Conversations.Message
  alias Agentic.LLM

  require Logger

  @idle_timeout :timer.minutes(30)

  defstruct [:conversation, :agent, :messages, :pending_response]

  ## Client API

  @doc """
  Starts a conversation server for the given conversation.
  """
  def start_link(conversation_id) do
    GenStateMachine.start_link(__MODULE__, conversation_id, name: via_tuple(conversation_id))
  end

  @doc """
  Gets the process name for a conversation.
  """
  def via_tuple(conversation_id) do
    {:via, Registry, {Agentic.ConversationRegistry, conversation_id}}
  end

  @doc """
  Sends a user message to the conversation.
  """
  def send_message(conversation_id, content, metadata \\ %{}) do
    GenStateMachine.call(via_tuple(conversation_id), {:user_message, content, metadata})
  end

  @doc """
  Gets the current state of the conversation.
  """
  def get_state(conversation_id) do
    GenStateMachine.call(via_tuple(conversation_id), :get_state)
  end

  @doc """
  Ends the conversation.
  """
  def end_conversation(conversation_id, reason \\ "completed") do
    GenStateMachine.cast(via_tuple(conversation_id), {:end_conversation, reason})
  end

  ## Server Callbacks

  @impl true
  def init(conversation_id) do
    case load_conversation(conversation_id) do
      {:ok, data} ->
        {:ok, :active, data}

      {:error, reason} ->
        {:stop, reason}
    end
  end

  @impl true
  def handle_event(:enter, _old_state, :active, data) do
    # Set idle timeout
    {:keep_state, data, [{:state_timeout, @idle_timeout, :idle_timeout}]}
  end

  def handle_event(:enter, _old_state, :waiting_input, data) do
    {:keep_state, data, [{:state_timeout, @idle_timeout, :idle_timeout}]}
  end

  def handle_event(:enter, _old_state, :processing, data) do
    {:keep_state, data}
  end

  def handle_event(:enter, _old_state, :completed, _data) do
    {:stop, :normal}
  end

  def handle_event(:enter, _old_state, :abandoned, _data) do
    {:stop, :normal}
  end

  # Handle user message
  def handle_event({:call, from}, {:user_message, content, metadata}, :active, data) do
    # Save user message
    {:ok, message} = save_message(data.conversation, Message.user(content, metadata))

    data = %{data | messages: data.messages ++ [message]}

    # Process with LLM
    {:next_state, :processing, data,
     [{:reply, from, {:ok, message}}, {:next_event, :internal, :process_llm}]}
  end

  def handle_event({:call, from}, {:user_message, content, metadata}, :waiting_input, data) do
    # Save user message
    {:ok, message} = save_message(data.conversation, Message.user(content, metadata))

    data = %{data | messages: data.messages ++ [message]}

    # Process with LLM
    {:next_state, :processing, data,
     [{:reply, from, {:ok, message}}, {:next_event, :internal, :process_llm}]}
  end

  def handle_event({:call, from}, {:user_message, _content, _metadata}, state, _data) do
    {:keep_state_and_data, [{:reply, from, {:error, {:invalid_state, state}}}]}
  end

  # Handle get_state
  def handle_event({:call, from}, :get_state, state, data) do
    response = %{
      state: state,
      conversation: data.conversation,
      message_count: length(data.messages)
    }

    {:keep_state_and_data, [{:reply, from, response}]}
  end

  # Handle LLM processing
  def handle_event(:internal, :process_llm, :processing, data) do
    case process_with_llm(data) do
      {:ok, response, updated_data} ->
        # Save assistant message
        {:ok, message} = save_message(data.conversation, response)

        updated_data = %{updated_data | messages: updated_data.messages ++ [message]}

        # Update conversation activity
        Conversations.touch_activity(data.conversation)

        # Broadcast the response
        broadcast_message(data.conversation, message)

        # Check if we need to handle tool calls
        if Enum.any?(response.tool_calls || []) do
          {:next_state, :processing, updated_data,
           [{:next_event, :internal, :process_tool_calls}]}
        else
          {:next_state, :waiting_input, updated_data}
        end

      {:error, reason} ->
        Logger.error("LLM processing error: #{inspect(reason)}")
        {:next_state, :active, data}
    end
  end

  # Handle tool call processing
  def handle_event(:internal, :process_tool_calls, :processing, data) do
    # Get the last message with tool calls
    last_message = List.last(data.messages)

    results =
      Enum.map(last_message.tool_calls, fn tool_call ->
        result = execute_tool(data.agent, tool_call)
        %{tool_call_id: tool_call["id"], result: result}
      end)

    # Save tool results
    {:ok, tool_message} =
      save_message(data.conversation, %{
        role: "tool",
        content: nil,
        tool_results: results
      })

    data = %{data | messages: data.messages ++ [tool_message]}

    # Continue processing with LLM
    {:keep_state, data, [{:next_event, :internal, :process_llm}]}
  end

  # Handle end conversation
  def handle_event(:cast, {:end_conversation, reason}, _state, data) do
    Conversations.complete_conversation(data.conversation, reason)
    {:next_state, :completed, data}
  end

  # Handle idle timeout
  def handle_event(:state_timeout, :idle_timeout, state, data)
      when state in [:active, :waiting_input] do
    Logger.info("Conversation #{data.conversation.id} idle timeout")
    Conversations.mark_abandoned(data.conversation)
    {:next_state, :abandoned, data}
  end

  ## Private Functions

  defp load_conversation(conversation_id) do
    conversation = Conversations.get_conversation_with_messages!(conversation_id)
    agent = conversation.agent && Agentic.Agents.get_agent_with_config!(conversation.agent_id)

    {:ok,
     %__MODULE__{
       conversation: conversation,
       agent: agent,
       messages: conversation.messages,
       pending_response: nil
     }}
  rescue
    Ecto.NoResultsError -> {:error, :not_found}
  end

  defp save_message(conversation, attrs) do
    Conversations.create_message(conversation, attrs)
  end

  defp process_with_llm(%{agent: nil}) do
    {:error, :no_agent_configured}
  end

  defp process_with_llm(data) do
    messages = Message.to_llm_format(data.messages)
    tools = Agentic.Agents.tools_for_llm(data.agent)

    case LLM.chat(data.agent, messages, tools: tools) do
      {:ok, response} ->
        assistant_message = %{
          role: "assistant",
          content: response.content,
          tool_calls: response.tool_calls || [],
          metadata: %{
            model: response.model,
            usage: response.usage
          }
        }

        {:ok, assistant_message, data}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp execute_tool(agent, tool_call) do
    tool_name = tool_call["function"]["name"]
    arguments = Jason.decode!(tool_call["function"]["arguments"])

    tool = Agentic.Agents.get_tool_by_name(agent, tool_name)

    if tool do
      case tool.type do
        "function" ->
          # Built-in function tools would be executed here
          %{status: "success", result: "Tool execution not implemented"}

        "http" ->
          # Execute HTTP request
          execute_http_tool(tool, arguments)

        "workflow" ->
          # Trigger a workflow
          %{status: "success", result: "Workflow trigger not implemented"}
      end
    else
      %{status: "error", error: "Tool not found: #{tool_name}"}
    end
  end

  defp execute_http_tool(tool, arguments) do
    config = tool.config

    url = config["url"] || config[:url]

    method =
      String.to_existing_atom(String.downcase(config["method"] || config[:method] || "get"))

    case Req.request(method: method, url: url, json: arguments) do
      {:ok, response} ->
        %{status: "success", result: response.body}

      {:error, reason} ->
        %{status: "error", error: inspect(reason)}
    end
  end

  defp broadcast_message(conversation, message) do
    Phoenix.PubSub.broadcast(
      Agentic.PubSub,
      "conversation:#{conversation.id}",
      {:new_message, message}
    )
  end
end
