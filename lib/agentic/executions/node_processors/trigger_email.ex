defmodule Agentic.Executions.NodeProcessors.TriggerEmail do
  @moduledoc """
  Processor for email trigger nodes.
  Structures inbound email data for downstream workflow access.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  @impl true
  def execute(_node, context) do
    # Structure email data for clear access in downstream nodes
    email_data = %{
      from: context["from"] || "",
      to: context["to"] || "",
      subject: context["subject"] || "",
      body: %{
        text: context["text"] || "",
        html: context["html"] || ""
      },
      attachments: context["attachments"] || [],
      headers: context["headers"] || "",
      received_at: DateTime.utc_now() |> DateTime.to_iso8601()
    }

    # Provide convenience accessors:
    # - email.from, email.to, email.subject
    # - email.body.text, email.body.html
    # - email.attachments[0].filename, etc.
    {:ok, %{email: email_data}}
  end
end
