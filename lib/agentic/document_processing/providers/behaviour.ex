defmodule Agentic.DocumentProcessing.Providers.Behaviour do
  @moduledoc """
  Behaviour for document OCR/extraction providers.

  Providers implement text extraction from documents (images, PDFs) using
  various backends like LLM vision APIs, cloud OCR services, or local tools.
  """

  @type extraction_result :: %{
          text: String.t(),
          pages: list(map()),
          metadata: map(),
          confidence: float() | nil
        }

  @doc """
  Extract text from a document binary.

  ## Parameters
    - document: Binary content of the document
    - opts: Provider-specific options including:
      - `:media_type` - MIME type of the document
      - `:credential` - Credential map with API keys
      - `:output_mode` - One of :plain_text, :by_page, :json_schema
      - `:schema` - JSON schema for structured extraction (when output_mode is :json_schema)

  ## Returns
    - `{:ok, extraction_result()}` on success
    - `{:error, term()}` on failure
  """
  @callback extract_text(binary(), keyword()) :: {:ok, extraction_result()} | {:error, term()}

  @doc """
  Returns the list of supported document formats for this provider.

  Format strings should be file extensions without the leading dot,
  e.g., ["png", "jpg", "jpeg", "pdf"]
  """
  @callback supported_formats() :: list(String.t())
end
