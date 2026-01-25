defmodule Agentic.Knowledge.Extractor do
  @moduledoc """
  Extracts text content from documents (PDF, text, markdown).

  Uses extractous_ex (Rust-based Tika wrapper) for robust extraction.
  Supports PDF, plain text, markdown, and other document formats.

  ## Usage

      iex> Extractor.extract("/path/to/document.pdf")
      {:ok, "extracted text content..."}

      iex> Extractor.extract("/path/to/nonexistent.pdf")
      {:error, {:extraction_failed, :file_not_found}}
  """

  require Logger

  # Limit text extraction to prevent memory issues on very large documents
  @max_length 500_000

  @doc """
  Extracts text content from a file at the given path.

  Returns `{:ok, text}` on success or `{:error, {:extraction_failed, reason}}` on failure.

  ## Options

  The function uses a default max_length of 500,000 characters to prevent
  memory issues with very large documents.

  ## Examples

      iex> Extractor.extract("/path/to/document.txt")
      {:ok, "file contents here"}

      iex> Extractor.extract("/path/to/document.pdf")
      {:ok, "extracted PDF text..."}

      iex> Extractor.extract("/nonexistent")
      {:error, {:extraction_failed, _reason}}
  """
  @spec extract(String.t()) :: {:ok, String.t()} | {:error, {:extraction_failed, term()}}
  def extract(file_path) when is_binary(file_path) do
    case ExtractousEx.extract_from_file(file_path, max_length: @max_length) do
      {:ok, %{content: content}} ->
        {:ok, String.trim(content)}

      {:ok, content} when is_binary(content) ->
        # Handle case where library returns just the string
        {:ok, String.trim(content)}

      {:error, reason} ->
        Logger.error("Failed to extract text from #{file_path}: #{inspect(reason)}")
        {:error, {:extraction_failed, reason}}
    end
  end

  @doc """
  Extracts text content from binary data.

  This function is provided for future use when extracting from in-memory data
  rather than files on disk.

  ## Examples

      iex> Extractor.extract_from_binary(<<...>>, "pdf")
      {:ok, "extracted text..."}
  """
  @spec extract_from_binary(binary(), String.t()) ::
          {:ok, String.t()} | {:error, {:extraction_failed, term()}}
  def extract_from_binary(data, _file_type) when is_binary(data) do
    case ExtractousEx.extract_from_bytes(data, max_length: @max_length) do
      {:ok, %{content: content}} ->
        {:ok, String.trim(content)}

      {:ok, content} when is_binary(content) ->
        {:ok, String.trim(content)}

      {:error, reason} ->
        Logger.error("Failed to extract text from binary data: #{inspect(reason)}")
        {:error, {:extraction_failed, reason}}
    end
  end
end
