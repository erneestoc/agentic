defmodule Agentic.Workers.DocumentProcessor do
  @moduledoc """
  Oban worker that processes uploaded documents through the knowledge pipeline.

  The pipeline stages are:
  1. Extract text from document (PDF, text, markdown)
  2. Check for severely malicious content
  3. Sanitize text to remove prompt injection patterns
  4. Chunk text into embedding-sized pieces
  5. Generate embeddings for each chunk
  6. Store chunks with embeddings in database

  Status updates are broadcast via PubSub at each stage so the UI can
  show real-time progress.

  ## Job Arguments

      %{
        "knowledge_source_id" => "uuid",
        "file_path" => "/tmp/uploads/file.pdf",
        "credential_id" => "openai-credential-uuid"
      }

  ## Error Handling

  Errors are captured and stored on the KnowledgeSource rather than raised,
  allowing users to see what went wrong. Failed documents can be retried
  by re-uploading.
  """

  use Oban.Worker, queue: :knowledge, max_attempts: 3

  alias Agentic.Knowledge
  alias Agentic.Knowledge.{Extractor, Chunker, Sanitizer}
  alias Agentic.Embeddings.OpenAI
  alias Phoenix.PubSub

  require Logger

  @embedding_batch_size 100

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    %{
      "knowledge_source_id" => source_id,
      "file_path" => file_path,
      "credential_id" => credential_id
    } = args

    source = Knowledge.get_knowledge_source!(source_id)

    result =
      with {:ok, source} <- update_status(source, "extracting_text"),
           {:ok, text} <- extract_text(file_path),
           {:ok, source} <- update_status(source, "chunking"),
           :ok <- check_severely_malicious(text),
           {sanitized_text, sanitization_log} <- sanitize_text(text),
           {:ok, source} <- store_sanitization_log(source, sanitization_log),
           chunks_data <- chunk_text(sanitized_text),
           {:ok, source, chunks} <- create_chunks(source, chunks_data),
           {:ok, source} <- update_status(source, "embedding"),
           {:ok, _chunks} <- embed_chunks(chunks, credential_id),
           {:ok, source} <- finalize_processing(source, length(chunks)) do
        cleanup_temp_file(file_path)
        broadcast_progress(source)
        {:ok, source}
      end

    case result do
      {:ok, _source} ->
        :ok

      {:error, reason} ->
        handle_failure(source, reason, file_path)
        {:error, reason}
    end
  end

  # Pipeline stage functions

  defp extract_text(file_path) do
    case Extractor.extract(file_path) do
      {:ok, text} when byte_size(text) > 0 ->
        {:ok, text}

      {:ok, _empty} ->
        {:error, "Document appears to be empty or could not be read"}

      {:error, {:extraction_failed, reason}} ->
        {:error, "Failed to extract text: #{inspect(reason)}"}
    end
  end

  defp check_severely_malicious(text) do
    if Sanitizer.severely_malicious?(text) do
      {:error, "Document rejected: contains severely malicious content"}
    else
      :ok
    end
  end

  defp sanitize_text(text) do
    Sanitizer.sanitize(text)
  end

  defp store_sanitization_log(source, []) do
    {:ok, source}
  end

  defp store_sanitization_log(source, log) do
    # Convert log to storable format
    log_data = Enum.map(log, fn entry ->
      %{
        "pattern" => entry.pattern,
        "matches" => entry.matches,
        "timestamp" => DateTime.to_iso8601(entry.timestamp)
      }
    end)

    Knowledge.update_knowledge_source(source, %{sanitization_log: log_data})
  end

  defp chunk_text(text) do
    text
    |> Chunker.chunk()
    |> Enum.map(fn {content, index} ->
      %{content: content, chunk_index: index}
    end)
  end

  defp create_chunks(source, chunks_data) do
    case Knowledge.create_chunks(source, chunks_data) do
      {:ok, count} ->
        Logger.info("Created #{count} chunks for knowledge source #{source.id}")
        # Reload source to get updated chunk_count, then fetch chunks
        source = Knowledge.get_knowledge_source!(source.id)
        chunks = Knowledge.list_chunks(source)
        {:ok, source, chunks}

      {:error, reason} ->
        {:error, "Failed to create chunks: #{inspect(reason)}"}
    end
  end

  defp embed_chunks(chunks, credential_id) do
    chunks
    |> Enum.chunk_every(@embedding_batch_size)
    |> Enum.reduce_while({:ok, []}, fn batch, {:ok, acc} ->
      case embed_batch(batch, credential_id) do
        {:ok, updated_chunks} ->
          {:cont, {:ok, acc ++ updated_chunks}}

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  defp embed_batch(chunks, credential_id) do
    texts = Enum.map(chunks, & &1.content)

    case OpenAI.embed_batch(texts, credential_id: credential_id) do
      {:ok, embeddings} ->
        # Update each chunk with its embedding
        results =
          Enum.zip(chunks, embeddings)
          |> Enum.map(fn {chunk, embedding} ->
            Knowledge.update_chunk_embedding(chunk, embedding, "openai")
          end)

        # Check if all updates succeeded
        case Enum.find(results, fn
               {:error, _} -> true
               _ -> false
             end) do
          nil ->
            {:ok, Enum.map(results, fn {:ok, chunk} -> chunk end)}

          {:error, reason} ->
            {:error, "Failed to store embedding: #{inspect(reason)}"}
        end

      {:error, reason} ->
        {:error, "Failed to generate embeddings: #{inspect(reason)}"}
    end
  end

  defp finalize_processing(source, chunk_count) do
    Knowledge.update_knowledge_source(source, %{
      status: "ready",
      chunk_count: chunk_count
    })
  end

  # Status and broadcasting

  defp update_status(source, status) do
    case Knowledge.update_status(source, status) do
      {:ok, updated_source} ->
        broadcast_progress(updated_source)
        {:ok, updated_source}

      {:error, reason} ->
        {:error, "Failed to update status: #{inspect(reason)}"}
    end
  end

  defp broadcast_progress(source) do
    PubSub.broadcast(
      Agentic.PubSub,
      "knowledge:#{source.id}",
      {:status_changed, source}
    )
  end

  defp broadcast_failure(source, reason) do
    PubSub.broadcast(
      Agentic.PubSub,
      "knowledge:#{source.id}",
      {:processing_failed, source, reason}
    )
  end

  # Error handling and cleanup

  defp handle_failure(source, reason, file_path) do
    error_message = format_error(reason)
    Logger.error("Document processing failed for #{source.id}: #{error_message}")

    case Knowledge.mark_failed(source, error_message) do
      {:ok, failed_source} ->
        broadcast_failure(failed_source, error_message)

      {:error, update_reason} ->
        Logger.error("Failed to mark source as failed: #{inspect(update_reason)}")
    end

    cleanup_temp_file(file_path)
  end

  defp format_error(reason) when is_binary(reason), do: reason
  defp format_error(reason), do: inspect(reason)

  defp cleanup_temp_file(file_path) do
    case File.rm(file_path) do
      :ok ->
        Logger.debug("Cleaned up temp file: #{file_path}")

      {:error, reason} ->
        Logger.warning("Failed to clean up temp file #{file_path}: #{inspect(reason)}")
    end
  end
end
