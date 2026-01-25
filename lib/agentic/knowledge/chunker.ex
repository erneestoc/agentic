defmodule Agentic.Knowledge.Chunker do
  @moduledoc """
  Recursive character text chunker for splitting documents into semantic chunks.

  Uses a hierarchical approach to split text while preserving natural boundaries:
  1. Try splitting by paragraph breaks ("\\n\\n")
  2. If chunks still too large, split by line breaks ("\\n")
  3. If still too large, split by sentences (". ")
  4. If still too large, split by words (" ")
  5. Last resort: split by character

  After splitting, small adjacent chunks are merged, and overlap is added
  between consecutive chunks to preserve context at boundaries.

  ## Options

    * `:chunk_size` - target size in tokens (default: 512)
    * `:overlap` - overlap in tokens between chunks (default: ~10% = 51)

  ## Token Estimation

  Uses a simple heuristic of ~4 characters per token. This is a reasonable
  approximation for English text without requiring a tokenizer.
  """

  @default_chunk_size 512
  @default_overlap 51
  @chars_per_token 4

  # Separators in order of preference (most preferred first)
  @separators ["\n\n", "\n", ". ", " ", ""]

  @doc """
  Splits text into chunks optimized for embedding and retrieval.

  Returns a list of `{content, index}` tuples where:
  - `content` is the chunk text
  - `index` is the sequential chunk index (0, 1, 2, ...)

  ## Examples

      iex> Chunker.chunk("Short text.")
      [{"Short text.", 0}]

      iex> Chunker.chunk("Para 1.\\n\\nPara 2.", chunk_size: 5)
      [{"Para 1.", 0}, {"Para 2.", 1}]
  """
  @spec chunk(String.t(), keyword()) :: [{String.t(), non_neg_integer()}]
  def chunk(text, opts \\ [])

  def chunk("", _opts), do: []

  def chunk(text, opts) when is_binary(text) do
    chunk_size = Keyword.get(opts, :chunk_size, @default_chunk_size)
    overlap = Keyword.get(opts, :overlap, @default_overlap)

    text
    |> String.trim()
    |> handle_empty_after_trim()
    |> recursive_split(@separators, chunk_size)
    |> merge_small_chunks(chunk_size)
    |> add_overlap(overlap)
    |> add_indices()
  end

  defp handle_empty_after_trim(""), do: []
  defp handle_empty_after_trim(text), do: text

  @doc """
  Estimates the number of tokens in a text string.

  Uses a simple heuristic of ~4 characters per token, which is
  a reasonable approximation for English text.

  ## Examples

      iex> Chunker.estimate_tokens("hello")
      1

      iex> Chunker.estimate_tokens("hello world")
      2
  """
  @spec estimate_tokens(String.t()) :: non_neg_integer()
  def estimate_tokens(text) when is_binary(text) do
    # Use grapheme count for proper unicode handling
    text
    |> String.graphemes()
    |> length()
    |> div(@chars_per_token)
    |> max(1)
  end

  def estimate_tokens(_), do: 0

  # If we got an empty list from handle_empty_after_trim, pass it through
  defp recursive_split([], _separators, _chunk_size), do: []

  # Base case: no separators left, split by character (grapheme)
  defp recursive_split(text, [], chunk_size) when is_binary(text) do
    char_limit = chunk_size * @chars_per_token

    text
    |> String.graphemes()
    |> Enum.chunk_every(char_limit)
    |> Enum.map(&Enum.join/1)
    |> Enum.reject(&empty_or_whitespace?/1)
  end

  defp recursive_split(text, [separator | rest_separators], chunk_size) when is_binary(text) do
    # If text already fits, return it
    if estimate_tokens(text) <= chunk_size do
      if empty_or_whitespace?(text) do
        []
      else
        [text]
      end
    else
      # Split by this separator
      parts = split_by_separator(text, separator)

      if length(parts) <= 1 do
        # Separator didn't help, try next one
        recursive_split(text, rest_separators, chunk_size)
      else
        # Recursively process each part that's still too large
        parts
        |> Enum.flat_map(fn part ->
          if estimate_tokens(part) > chunk_size do
            recursive_split(part, rest_separators, chunk_size)
          else
            if empty_or_whitespace?(part), do: [], else: [part]
          end
        end)
      end
    end
  end

  defp split_by_separator(text, "") do
    # Empty separator means character-level split
    [text]
  end

  defp split_by_separator(text, separator) do
    text
    |> String.split(separator, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&empty_or_whitespace?/1)
  end

  defp empty_or_whitespace?(str) do
    String.trim(str) == ""
  end

  # Merge adjacent small chunks that together would fit within chunk_size
  defp merge_small_chunks([], _chunk_size), do: []

  defp merge_small_chunks(chunks, chunk_size) when is_list(chunks) do
    chunks
    |> Enum.reduce([], fn chunk, acc ->
      case acc do
        [] ->
          [chunk]

        [last | rest] ->
          combined = last <> " " <> chunk
          combined_tokens = estimate_tokens(combined)

          if combined_tokens <= chunk_size do
            [combined | rest]
          else
            [chunk | acc]
          end
      end
    end)
    |> Enum.reverse()
  end

  # Add overlap from previous chunk to current chunk
  defp add_overlap([], _overlap), do: []
  defp add_overlap([single], _overlap), do: [single]

  defp add_overlap(chunks, overlap) when overlap <= 0, do: chunks

  defp add_overlap(chunks, overlap) do
    overlap_chars = overlap * @chars_per_token

    chunks
    |> Enum.with_index()
    |> Enum.map(fn {chunk, idx} ->
      if idx == 0 do
        chunk
      else
        # Get the end of the previous chunk
        prev_chunk = Enum.at(chunks, idx - 1)
        overlap_text = get_overlap_text(prev_chunk, overlap_chars)

        if overlap_text != "" and not String.starts_with?(chunk, overlap_text) do
          overlap_text <> " " <> chunk
        else
          chunk
        end
      end
    end)
  end

  defp get_overlap_text(text, char_count) do
    graphemes = String.graphemes(text)
    total = length(graphemes)

    if total <= char_count do
      ""
    else
      graphemes
      |> Enum.drop(total - char_count)
      |> Enum.join()
      |> String.trim()
      |> trim_to_word_boundary()
    end
  end

  # Try to trim to a word boundary for cleaner overlap
  defp trim_to_word_boundary(text) do
    case String.split(text, " ", parts: 2) do
      [_partial, rest] when rest != "" -> rest
      _ -> text
    end
  end

  defp add_indices(chunks) do
    chunks
    |> Enum.with_index()
    |> Enum.map(fn {chunk, idx} -> {chunk, idx} end)
  end
end
