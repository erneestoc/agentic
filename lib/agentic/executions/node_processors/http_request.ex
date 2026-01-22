defmodule Agentic.Executions.NodeProcessors.HTTPRequest do
  @moduledoc """
  Processor for HTTP request nodes.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  require Logger

  @impl true
  def execute(node, context) do
    config = node.config

    url = render_template(config["url"] || config[:url] || "", context)
    method = String.downcase(config["method"] || config[:method] || "get")
    headers = config["headers"] || config[:headers] || %{}
    body = config["body"] || config[:body]

    # Render body template if present
    body =
      if is_binary(body) do
        rendered = render_template(body, context)

        case Jason.decode(rendered) do
          {:ok, decoded} -> decoded
          {:error, _} -> rendered
        end
      else
        body
      end

    method_atom = String.to_existing_atom(method)

    opts = [
      method: method_atom,
      url: url,
      headers: Enum.map(headers, fn {k, v} -> {k, render_template(v, context)} end)
    ]

    opts = if body, do: Keyword.put(opts, :json, body), else: opts

    case Req.request(opts) do
      {:ok, %{status: status, body: response_body}} when status in 200..299 ->
        {:ok, %{response: response_body, status: status}}

      {:ok, %{status: status, body: response_body}} ->
        Logger.warning("HTTP request returned status #{status}: #{inspect(response_body)}")
        {:error, %{status: status, body: response_body}}

      {:error, reason} ->
        Logger.error("HTTP request failed: #{inspect(reason)}")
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
