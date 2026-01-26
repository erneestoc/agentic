defmodule Agentic.Integrations.Stripe.WebhookHandlerTest do
  use Agentic.DataCase, async: false

  alias Agentic.Integrations.Stripe.ProcessedEvent
  alias Agentic.Integrations.Stripe.WebhookHandler

  describe "ProcessedEvent changeset" do
    test "valid attributes produce a valid changeset" do
      attrs = %{
        event_id: "evt_test_valid_123",
        credential_id: Ecto.UUID.generate(),
        event_type: "checkout.session.completed",
        processed_at: DateTime.utc_now(:second)
      }

      changeset = ProcessedEvent.changeset(%ProcessedEvent{}, attrs)

      assert changeset.valid?
    end

    test "missing event_id produces an error" do
      attrs = %{
        credential_id: Ecto.UUID.generate(),
        event_type: "checkout.session.completed",
        processed_at: DateTime.utc_now(:second)
      }

      changeset = ProcessedEvent.changeset(%ProcessedEvent{}, attrs)

      refute changeset.valid?
      assert %{event_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "missing credential_id produces an error" do
      attrs = %{
        event_id: "evt_test_missing_cred",
        event_type: "checkout.session.completed",
        processed_at: DateTime.utc_now(:second)
      }

      changeset = ProcessedEvent.changeset(%ProcessedEvent{}, attrs)

      refute changeset.valid?
      assert %{credential_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "missing event_type produces an error" do
      attrs = %{
        event_id: "evt_test_missing_type",
        credential_id: Ecto.UUID.generate(),
        processed_at: DateTime.utc_now(:second)
      }

      changeset = ProcessedEvent.changeset(%ProcessedEvent{}, attrs)

      refute changeset.valid?
      assert %{event_type: ["can't be blank"]} = errors_on(changeset)
    end

    test "missing processed_at produces an error" do
      attrs = %{
        event_id: "evt_test_missing_time",
        credential_id: Ecto.UUID.generate(),
        event_type: "checkout.session.completed"
      }

      changeset = ProcessedEvent.changeset(%ProcessedEvent{}, attrs)

      refute changeset.valid?
      assert %{processed_at: ["can't be blank"]} = errors_on(changeset)
    end

    test "duplicate event_id produces unique constraint error" do
      credential_id = Ecto.UUID.generate()
      now = DateTime.utc_now(:second)

      attrs = %{
        event_id: "evt_test_duplicate_#{System.unique_integer([:positive])}",
        credential_id: credential_id,
        event_type: "checkout.session.completed",
        processed_at: now
      }

      # Insert first record
      {:ok, _} =
        %ProcessedEvent{}
        |> ProcessedEvent.changeset(attrs)
        |> Repo.insert()

      # Attempt duplicate insert
      {:error, changeset} =
        %ProcessedEvent{}
        |> ProcessedEvent.changeset(attrs)
        |> Repo.insert()

      assert %{event_id: ["has already been taken"]} = errors_on(changeset)
    end
  end

  describe "idempotency detection" do
    test "already_processed event returns {:ok, :already_processed}" do
      credential_id = Ecto.UUID.generate()
      event_id = "evt_test_idempotent_#{System.unique_integer([:positive])}"

      # Pre-insert a processed event record
      {:ok, _} =
        %ProcessedEvent{}
        |> ProcessedEvent.changeset(%{
          event_id: event_id,
          credential_id: credential_id,
          event_type: "checkout.session.completed",
          processed_at: DateTime.utc_now(:second)
        })
        |> Repo.insert()

      # Build a mock Stripe event struct
      event = %Stripe.Event{
        id: event_id,
        type: "checkout.session.completed",
        livemode: false,
        data: %{
          object: %{
            "id" => "cs_test_123",
            "payment_status" => "paid",
            "amount_total" => 2999,
            "currency" => "usd",
            "customer_details" => %{"email" => "test@example.com"},
            "metadata" => %{}
          }
        }
      }

      credential = %{id: credential_id}

      assert {:ok, :already_processed} = WebhookHandler.handle_event(event, credential)
    end

    test "unhandled event type returns {:ok, :ignored}" do
      event = %Stripe.Event{
        id: "evt_test_ignored_#{System.unique_integer([:positive])}",
        type: "payment_intent.succeeded",
        livemode: false,
        data: %{object: %{}}
      }

      credential = %{id: Ecto.UUID.generate()}

      assert {:ok, :ignored} = WebhookHandler.handle_event(event, credential)
    end
  end

  describe "trigger data extraction" do
    test "checkout.session.completed extracts correct trigger data" do
      # This test exercises the full handle_event flow for a checkout session.
      # Since there are no matching triggers in the DB, it will process
      # the event (record it) but not create any executions.
      credential_id = Ecto.UUID.generate()
      event_id = "evt_test_extract_#{System.unique_integer([:positive])}"

      event = %Stripe.Event{
        id: event_id,
        type: "checkout.session.completed",
        livemode: false,
        data: %{
          object: %{
            "id" => "cs_test_session_456",
            "payment_status" => "paid",
            "amount_total" => 5000,
            "currency" => "usd",
            "customer_details" => %{"email" => "buyer@example.com"},
            "metadata" => %{"order_ref" => "ORD-789"}
          }
        }
      }

      credential = %{id: credential_id}

      # Should process successfully (no matching triggers, but event is recorded)
      assert {:ok, :processed} = WebhookHandler.handle_event(event, credential)

      # Verify the event was recorded for idempotency
      assert Repo.exists?(
               from(e in ProcessedEvent, where: e.event_id == ^event_id)
             )
    end

    test "processing the same event twice returns already_processed on second call" do
      credential_id = Ecto.UUID.generate()
      event_id = "evt_test_twice_#{System.unique_integer([:positive])}"

      event = %Stripe.Event{
        id: event_id,
        type: "checkout.session.completed",
        livemode: false,
        data: %{
          object: %{
            "id" => "cs_test_twice_session",
            "payment_status" => "paid",
            "amount_total" => 1000,
            "currency" => "usd",
            "customer_details" => %{"email" => "repeat@example.com"},
            "metadata" => %{}
          }
        }
      }

      credential = %{id: credential_id}

      # First call processes
      assert {:ok, :processed} = WebhookHandler.handle_event(event, credential)

      # Second call detects duplicate
      assert {:ok, :already_processed} = WebhookHandler.handle_event(event, credential)
    end
  end
end
