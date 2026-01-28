defmodule Agentic.Executions.NodeProcessors.ExtractText do
  @moduledoc """
  Processor for Extract Text nodes.

  Extracts text from documents (PDFs and images) using LLM vision APIs.
  Supports multiple output modes: plain_text, by_page, and json_schema.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  require Logger

  alias Agentic.Credentials
  alias Agentic.DocumentProcessing.DocumentProcessor

  @impl true
  def execute(node, context) do
    config = node.config

    credential_id = get_config(config, "credential_id", nil)
    document_url = get_config(config, "document_url", nil)
    document_path = get_config(config, "document_path", nil)
    output_mode = get_config(config, "output_mode", "plain_text")
    schema = get_config(config, "schema", nil)
    on_error = get_config(config, "on_error", "fail")

    with {:ok, document} <- get_document(document_url, document_path, context),
         {:ok, credential_config} <- build_credential_config(credential_id) do
      opts = [
        provider: :llm_vision,
        credential: credential_config,
        output_mode: normalize_output_mode(output_mode),
        on_error: on_error
      ]

      # Add schema if json_schema mode
      opts =
        if output_mode == "json_schema" && schema do
          parsed_schema = parse_schema(schema)
          Keyword.put(opts, :schema, parsed_schema)
        else
          opts
        end

      case DocumentProcessor.process(document, opts) do
        {:ok, result} ->
          {:ok, build_output(result, output_mode)}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  # Config extraction - handle both atom and string keys
  defp get_config(config, key, default) do
    config[key] || config[String.to_atom(key)] || default
  end

  # Get document from URL or context path
  defp get_document(nil, nil, _context) do
    {:error, {:config_error, "Either document_url or document_path must be configured"}}
  end

  defp get_document(url, _path, context) when is_binary(url) and url != "" do
    # Render template variables in URL
    rendered_url = render_template(url, context)
    {:ok, {:url, rendered_url}}
  end

  defp get_document(_url, path, context) when is_binary(path) and path != "" do
    # Extract document binary from context using dot notation path
    case get_in_path(context, path) do
      nil ->
        {:error, {:context_error, "Document not found at path: #{path}"}}

      binary when is_binary(binary) ->
        {:ok, binary}

      # Handle base64-encoded data
      %{"data" => data} when is_binary(data) ->
        {:ok, Base.decode64!(data)}

      other ->
        {:error, {:context_error, "Expected binary data at path #{path}, got: #{inspect(other)}"}}
    end
  end

  defp get_document(_url, _path, _context) do
    {:error, {:config_error, "Either document_url or document_path must be configured"}}
  end

  # Build credential config for DocumentProcessor
  defp build_credential_config(nil) do
    {:error, {:config_error, "credential_id is required"}}
  end

  defp build_credential_config(credential_id) do
    credential = Credentials.get_credential!(credential_id)

    case Credentials.get_config(credential) do
      {:ok, config} ->
        {:ok,
         %{
           provider: credential.provider,
           api_key: config["api_key"],
           base_url: config["base_url"]
         }}

      {:error, reason} ->
        {:error, {:credential_error, reason}}
    end
  end

  # Normalize output mode to atom
  defp normalize_output_mode("plain_text"), do: :plain_text
  defp normalize_output_mode("by_page"), do: :by_page
  defp normalize_output_mode("json_schema"), do: :json_schema
  defp normalize_output_mode(_), do: :plain_text

  # Parse schema from JSON string or map
  defp parse_schema(schema) when is_binary(schema) do
    case Jason.decode(schema) do
      {:ok, parsed} -> parsed
      {:error, _} -> %{}
    end
  end

  defp parse_schema(schema) when is_map(schema), do: schema
  defp parse_schema(_), do: %{}

  # Build output based on mode
  defp build_output(result, "by_page") do
    %{
      text: result.text,
      pages: result.pages,
      metadata: result.metadata
    }
  end

  defp build_output(result, "json_schema") do
    # For json_schema mode, data is the parsed structured data
    %{
      text: result.text,
      data: result[:data] || extract_json_from_text(result.text),
      metadata: result.metadata
    }
  end

  defp build_output(result, _mode) do
    %{
      text: result.text,
      metadata: result.metadata
    }
  end

  # Attempt to extract JSON from text (fallback for json_schema mode)
  defp extract_json_from_text(text) when is_binary(text) do
    case Jason.decode(text) do
      {:ok, data} -> data
      {:error, _} -> nil
    end
  end

  defp extract_json_from_text(_), do: nil

  # Render template variables in strings
  defp render_template(template, context) when is_binary(template) do
    Regex.replace(~r/\{\{(\w+(?:\.\w+)*)\}\}/, template, fn _, path ->
      value = get_in_path(context, path)
      to_string(value || "")
    end)
  end

  defp render_template(other, _context), do: other

  # Get value from nested map using dot notation path
  defp get_in_path(data, path) when is_binary(path) do
    path
    |> String.split(".")
    |> Enum.reduce(data, fn key, acc ->
      case acc do
        %{^key => value} ->
          value

        map when is_map(map) ->
          # Try both string and atom keys
          Map.get(map, key) || Map.get(map, String.to_atom(key))

        list when is_list(list) ->
          # Support numeric index for lists (e.g., "attachments.0.data")
          case Integer.parse(key) do
            {index, ""} -> Enum.at(list, index)
            _ -> nil
          end

        _ ->
          nil
      end
    end)
  end
end
