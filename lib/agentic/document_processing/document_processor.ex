defmodule Agentic.DocumentProcessing.DocumentProcessor do
  @moduledoc """
  Main orchestration module for document text extraction.

  Handles document type detection, file validation, URL downloads,
  and routes to the configured extraction provider.

  ## Usage

      # From binary
      {:ok, result} = DocumentProcessor.process(document_binary, provider: :llm_vision)

      # From URL
      {:ok, result} = DocumentProcessor.process({:url, "https://example.com/doc.pdf"}, credential: credential)

  ## Options

    - `:provider` - Extraction provider (default: `:llm_vision`)
    - `:credential` - Credential map or ID for API authentication
    - `:output_mode` - One of `:plain_text`, `:by_page`, `:json_schema` (default: `:plain_text`)
    - `:schema` - JSON schema for structured extraction (when output_mode is `:json_schema`)
    - `:on_error` - Error handling mode: `"fail"` (default) or `"continue"`

  ## Returns

      {:ok, %{
        text: "extracted text",
        pages: [%{page: 1, text: "..."}],
        metadata: %{
          provider: "llm_vision",
          processing_time_ms: 1234,
          document_type: "image/png",
          file_size_bytes: 12345
        }
      }}
  """

  require Logger

  alias Agentic.DocumentProcessing.Providers.LLMVision

  # Maximum file size: 10MB
  @max_file_size 10 * 1024 * 1024

  # Magic bytes for document type detection
  @jpeg_magic <<0xFF, 0xD8>>
  @png_magic <<0x89, 0x50, 0x4E, 0x47>>
  @gif_magic <<0x47, 0x49, 0x46, 0x38>>
  @pdf_magic <<0x25, 0x50, 0x44, 0x46>>
  # WEBP: RIFF....WEBP
  @riff_magic <<0x52, 0x49, 0x46, 0x46>>
  @webp_marker "WEBP"

  @doc """
  Process a document and extract text.

  Accepts either binary document content or a URL tuple `{:url, url_string}`.

  ## Examples

      # Binary document
      {:ok, result} = DocumentProcessor.process(file_binary, credential: my_credential)

      # URL download
      {:ok, result} = DocumentProcessor.process({:url, "https://example.com/doc.pdf"}, [])

  """
  def process(document, opts \\ [])

  def process({:url, url}, opts) when is_binary(url) do
    case download_document(url) do
      {:ok, binary} ->
        process(binary, opts)

      {:error, reason} ->
        handle_error({:download_failed, reason}, opts)
    end
  end

  def process(document, opts) when is_binary(document) do
    start_time = System.monotonic_time(:millisecond)

    with :ok <- validate_file_size(document),
         {:ok, document_type} <- detect_document_type(document),
         {:ok, result} <- extract_text(document, document_type, opts) do
      end_time = System.monotonic_time(:millisecond)

      {:ok,
       %{
         text: result.text,
         pages: result.pages || [],
         metadata:
           Map.merge(result.metadata || %{}, %{
             provider: provider_name(opts),
             processing_time_ms: end_time - start_time,
             document_type: document_type,
             file_size_bytes: byte_size(document)
           })
       }}
    else
      {:error, reason} ->
        handle_error(reason, opts)
    end
  end

  # Download document from URL
  defp download_document(url) do
    Logger.debug("Downloading document from: #{url}")

    case Req.get(url, receive_timeout: 60_000, max_retries: 2) do
      {:ok, %{status: 200, body: body}} when is_binary(body) ->
        if byte_size(body) > @max_file_size do
          {:error, {:file_too_large, byte_size(body), @max_file_size}}
        else
          {:ok, body}
        end

      {:ok, %{status: status}} ->
        {:error, {:http_error, status}}

      {:error, reason} ->
        {:error, {:request_failed, reason}}
    end
  end

  # Validate file size limit
  defp validate_file_size(document) when byte_size(document) > @max_file_size do
    {:error, {:file_too_large, byte_size(document), @max_file_size}}
  end

  defp validate_file_size(_document), do: :ok

  # Detect document type from magic bytes
  defp detect_document_type(<<@jpeg_magic, _rest::binary>>), do: {:ok, "image/jpeg"}
  defp detect_document_type(<<@png_magic, _rest::binary>>), do: {:ok, "image/png"}
  defp detect_document_type(<<@gif_magic, _rest::binary>>), do: {:ok, "image/gif"}
  defp detect_document_type(<<@pdf_magic, _rest::binary>>), do: {:ok, "application/pdf"}

  # WEBP detection: starts with RIFF, has WEBP at bytes 8-11
  defp detect_document_type(<<@riff_magic, _size::binary-size(4), @webp_marker, _rest::binary>>) do
    {:ok, "image/webp"}
  end

  defp detect_document_type(_document) do
    {:error, {:unsupported_format, "Supported formats: jpeg, png, gif, webp, pdf"}}
  end

  # Extract text using configured provider
  # Both images and PDFs route to LLM Vision - vision APIs handle both natively
  defp extract_text(document, document_type, opts) do
    provider = Keyword.get(opts, :provider, :llm_vision)
    output_mode = Keyword.get(opts, :output_mode, :plain_text)
    credential = Keyword.get(opts, :credential)
    schema = Keyword.get(opts, :schema)

    provider_opts = [
      media_type: document_type,
      output_mode: output_mode,
      credential: credential,
      schema: schema
    ]

    case provider do
      :llm_vision ->
        LLMVision.extract_text(document, provider_opts)

      other ->
        {:error, {:unsupported_provider, other}}
    end
  end

  # Get provider name for metadata
  defp provider_name(opts) do
    case Keyword.get(opts, :provider, :llm_vision) do
      :llm_vision -> "llm_vision"
      other -> to_string(other)
    end
  end

  # Handle errors based on on_error config
  defp handle_error(reason, opts) do
    on_error = Keyword.get(opts, :on_error, "fail")

    case on_error do
      "continue" ->
        Logger.warning("Document processing error (continuing): #{inspect(reason)}")

        {:ok,
         %{
           text: "",
           pages: [],
           metadata: %{},
           warning: format_error(reason)
         }}

      _ ->
        Logger.error("Document processing error: #{inspect(reason)}")
        {:error, reason}
    end
  end

  # Format error for warning message
  defp format_error({:file_too_large, actual, max}) do
    "File too large: #{actual} bytes (max: #{max} bytes)"
  end

  defp format_error({:download_failed, reason}) do
    "Download failed: #{inspect(reason)}"
  end

  defp format_error({:unsupported_format, msg}) do
    "Unsupported format: #{msg}"
  end

  defp format_error(reason) do
    inspect(reason)
  end
end
