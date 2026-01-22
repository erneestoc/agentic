defmodule Agentic.Executions.NodeProcessors.SendWhatsApp do
  @moduledoc """
  Processor for sending WhatsApp messages.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Integrations
  alias Agentic.Integrations.WhatsApp.Adapter

  @impl true
  def execute(node, context) do
    config = node.config

    integration_id = config["integration_id"] || config[:integration_id]
    to = render_template(config["to"] || config[:to] || "", context)
    message = render_template(config["message"] || config[:message] || "", context)
    template_id = config["template_id"] || config[:template_id]

    integration = Integrations.get_integration!(integration_id)
    whatsapp_config = Integrations.get_whatsapp_config(integration)

    result =
      if template_id do
        Adapter.send_template_message(whatsapp_config, to, template_id)
      else
        Adapter.send_text_message(whatsapp_config, to, message)
      end

    case result do
      {:ok, response} ->
        {:ok, %{success: true, response: response}}

      {:error, reason} ->
        {:error, reason}
    end
  end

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
