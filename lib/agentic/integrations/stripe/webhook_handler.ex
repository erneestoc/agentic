defmodule Agentic.Integrations.Stripe.WebhookHandler do
  @moduledoc """
  Handles incoming Stripe webhook events.

  Provides idempotent event processing — duplicate events are detected and skipped.
  Currently handles checkout.session.completed events by finding matching Stripe
  triggers and creating workflow executions.
  """

  require Logger

  import Ecto.Query

  alias Agentic.Repo
  alias Agentic.Integrations.Stripe.ProcessedEvent
  alias Agentic.Workflows
  alias Agentic.Executions
  alias Agentic.Workers.WorkflowExecutor

  @doc """
  Handles a verified Stripe event.

  Checks idempotency first — if the event has already been processed, it is skipped.
  Dispatches to the appropriate handler based on event type.

  Returns `{:ok, :processed}`, `{:ok, :already_processed}`, or `{:ok, :ignored}`.
  """
  def handle_event(%Stripe.Event{} = event, credential) do
    if already_processed?(event.id) do
      Logger.info("Stripe event #{event.id} already processed, skipping")
      {:ok, :already_processed}
    else
      dispatch_event(event, credential)
    end
  end

  defp dispatch_event(%Stripe.Event{type: "checkout.session.completed"} = event, credential) do
    handle_checkout_completed(event, credential)
  end

  defp dispatch_event(%Stripe.Event{type: type, id: id}, _credential) do
    Logger.info("Ignoring unhandled Stripe event type: #{type} (#{id})")
    {:ok, :ignored}
  end

  defp handle_checkout_completed(%Stripe.Event{} = event, credential) do
    session = event.data.object

    # Build trigger data from the checkout session.
    # The session may come as a struct or a string-keyed map depending on
    # how stripity_stripe deserialises it, so use safe access throughout.
    trigger_data = %{
      "event_id" => event.id,
      "event_type" => event.type,
      "session_id" => safe_get(session, :id, "id"),
      "payment_status" => safe_get(session, :payment_status, "payment_status"),
      "amount_total" => safe_get(session, :amount_total, "amount_total"),
      "currency" => safe_get(session, :currency, "currency"),
      "customer_email" => get_customer_email(session),
      "metadata" => safe_get(session, :metadata, "metadata") || %{},
      "livemode" => event.livemode
    }

    # Find triggers of type "stripe" whose config references this credential
    credential_id_str = to_string(credential.id)

    triggers =
      Workflows.list_triggers_by_type("stripe")
      |> Enum.filter(fn trigger ->
        to_string(trigger.config["credential_id"]) == credential_id_str
      end)

    Logger.info(
      "Stripe checkout.session.completed #{event.id}: " <>
        "found #{length(triggers)} matching trigger(s) for credential #{credential_id_str}"
    )

    for trigger <- triggers do
      case Executions.create_execution_from_trigger(trigger, trigger_data) do
        {:ok, execution} ->
          %{execution_id: execution.id}
          |> WorkflowExecutor.new()
          |> Oban.insert()

          Logger.info("Queued execution #{execution.id} for Stripe trigger #{trigger.id}")

        {:error, reason} ->
          Logger.error(
            "Failed to create execution for Stripe trigger #{trigger.id}: #{inspect(reason)}"
          )
      end
    end

    record_processed(event.id, credential.id, event.type)

    {:ok, :processed}
  end

  # Idempotency helpers

  defp already_processed?(event_id) do
    Repo.exists?(from(e in ProcessedEvent, where: e.event_id == ^event_id))
  end

  defp record_processed(event_id, credential_id, event_type) do
    %ProcessedEvent{}
    |> ProcessedEvent.changeset(%{
      event_id: event_id,
      credential_id: credential_id,
      event_type: event_type,
      processed_at: DateTime.utc_now(:second)
    })
    |> Repo.insert(on_conflict: :nothing)
  end

  # Safe accessors that work with both structs and string-keyed maps

  defp safe_get(data, atom_key, _string_key) when is_struct(data) do
    Map.get(data, atom_key)
  end

  defp safe_get(data, _atom_key, string_key) when is_map(data) do
    Map.get(data, string_key)
  end

  defp safe_get(_data, _atom_key, _string_key), do: nil

  defp get_customer_email(session) do
    # customer_details may be a nested struct or map
    customer_details =
      safe_get(session, :customer_details, "customer_details")

    case customer_details do
      %{email: email} when is_binary(email) -> email
      %{"email" => email} when is_binary(email) -> email
      _ -> nil
    end
  end
end
