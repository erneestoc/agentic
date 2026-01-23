defmodule Agentic.Executions.NodeProcessors.SendSlack do
  @moduledoc """
  Processor for sending Slack messages.

  Sends messages to Slack channels using the Slack Web API.
  Supports both plain text and Block Kit JSON for rich formatting.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Integrations
  alias Agentic.Integrations.Slack.Adapter

  @impl true
  def execute(node, context) do
    config = node.config

    integration_id = config["integration_id"] || config[:integration_id]
    channel = render_template(config["channel"] || config[:channel] || "", context)
    message = render_template(config["message"] || config[:message] || "", context)
    blocks = config["blocks"] || config[:blocks]
    thread_ts = config["thread_ts"] || config[:thread_ts]

    integration = Integrations.get_integration!(integration_id)
    slack_config = Integrations.get_slack_config(integration)

    opts =
      []
      |> maybe_add(:blocks, blocks)
      |> maybe_add(:thread_ts, thread_ts)

    case Adapter.post_message(slack_config, channel, message, opts) do
      {:ok, response} ->
        {:ok,
         %{
           success: true,
           ts: response["ts"],
           channel: response["channel"]
         }}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp maybe_add(opts, _key, nil), do: opts
  defp maybe_add(opts, key, value), do: Keyword.put(opts, key, value)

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
