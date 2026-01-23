defmodule Agentic.Executions.NodeProcessors.SendSMS do
  @moduledoc """
  Processor for sending SMS messages via Twilio.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Integrations
  alias Agentic.Integrations.SMS.Adapter

  @impl true
  def execute(node, context) do
    config = node.config

    integration_id = config["integration_id"] || config[:integration_id]
    to = render_template(config["to"] || config[:to] || "", context)
    message = render_template(config["message"] || config[:message] || "", context)

    # Validate E.164 format before attempting to send
    case Adapter.validate_e164(to) do
      :ok ->
        send_sms(integration_id, to, message)

      {:error, :invalid_e164} ->
        {:error, "Invalid phone number format. Must be E.164 (+1234567890)"}
    end
  end

  defp send_sms(integration_id, to, message) do
    integration = Integrations.get_integration!(integration_id)
    sms_config = Integrations.get_sms_config(integration)

    case Adapter.send_message(sms_config, to, message) do
      {:ok, %{sid: sid, status: status}} ->
        {:ok, %{success: true, sid: sid, status: status}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # Template rendering (same pattern as SendWhatsApp)
  defp render_template(template, context) when is_binary(template) do
    Regex.replace(~r/\{\{(\w+(?:\.\w+)*)\}\}/, template, fn _, path ->
      value = get_in_path(context, path)
      to_string(value || "")
    end)
  end

  defp render_template(other, _context), do: other

  defp get_in_path(data, path) when is_binary(path) do
    path
    |> String.split(".")
    |> Enum.reduce(data, fn key, acc ->
      case acc do
        %{^key => value} -> value
        map when is_map(map) -> Map.get(map, key)
        _ -> nil
      end
    end)
  end
end
